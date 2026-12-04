defmodule Asthetix.AuditTest do
  # Spec 02 §7, spec 05 R3.
  use Asthetix.DataCase, async: true

  import Asthetix.RLSHelpers

  alias Asthetix.Audit
  alias Asthetix.Audit.{AccessEvent, AuditEvent}
  alias Asthetix.Scope

  defp doctor_scope(clinic_ids) do
    %Scope{
      user: %{id: Ecto.UUID.generate()},
      display_name: "Dra. Test",
      role: :doctor,
      clinic_ids: clinic_ids,
      request_id: "req-1"
    }
  end

  defp count(table), do: Repo.query!("SELECT count(*)::int FROM #{table}").rows |> hd() |> hd()

  describe "record_access/4" do
    test "records who read what, inside the caller's scope" do
      clinic = Ecto.UUID.generate()
      patient = Ecto.UUID.generate()
      scope = doctor_scope([clinic])

      {:ok, event} =
        as_tester([clinic_ids: [clinic]], fn ->
          Audit.record_access(scope, :view_record, {"visits", Ecto.UUID.generate()},
            clinic_id: clinic,
            patient_id: patient
          )
        end)

      assert %AccessEvent{action: :view_record, channel: :ui, actor_role: "doctor"} = event
      assert event.actor_display_name == "Dra. Test"
      assert event.clinic_id == clinic
      assert event.at
    end

    test "takes clinic and patient from the resource struct" do
      clinic = Ecto.UUID.generate()
      patient = Ecto.UUID.generate()

      resource = %AccessEvent{
        id: Ecto.UUID.generate(),
        clinic_id: clinic,
        patient_id: patient,
        __meta__: %Ecto.Schema.Metadata{source: "probe_resources", state: :loaded}
      }

      {:ok, event} = Audit.record_access(doctor_scope([clinic]), :export, resource)
      assert event.clinic_id == clinic
      assert event.patient_id == patient
      assert event.resource_table == "probe_resources"
    end

    test "requires a clinic or a patient" do
      assert {:error, changeset} =
               Audit.record_access(
                 doctor_scope([]),
                 :view_record,
                 {"visits", Ecto.UUID.generate()}
               )

      assert "clinic_id or patient_id is required" in errors_on(changeset).clinic_id
    end

    test "cannot be written into a clinic outside the scope (RLS)" do
      mine = Ecto.UUID.generate()
      other = Ecto.UUID.generate()

      result =
        as_tester([clinic_ids: [mine]], fn ->
          in_savepoint(fn ->
            Audit.record_access(
              doctor_scope([mine]),
              :view_record,
              {"visits", Ecto.UUID.generate()},
              clinic_id: other
            )
          end)
        end)

      assert {:error, %Postgrex.Error{} = error} = result
      assert pg_code(error) == :insufficient_privilege
    end

    test "a patient sees accesses to their data across clinics, and nothing else" do
      patient = Ecto.UUID.generate()
      someone_else = Ecto.UUID.generate()
      [c1, c2] = [Ecto.UUID.generate(), Ecto.UUID.generate()]

      for {clinic, p} <- [{c1, patient}, {c2, patient}, {c1, someone_else}] do
        {:ok, _} =
          Audit.record_access(
            doctor_scope([clinic]),
            :view_record,
            {"visits", Ecto.UUID.generate()},
            clinic_id: clinic,
            patient_id: p
          )
      end

      assert as_tester([patient_id: patient], fn -> count("access_events") end) == 2
      assert as_tester([clinic_ids: [c2]], fn -> count("access_events") end) == 1
      assert as_tester([], fn -> count("access_events") end) == 0
    end

    test "access events are insert-only" do
      clinic = Ecto.UUID.generate()

      {:ok, _} =
        Audit.record_access(
          doctor_scope([clinic]),
          :view_record,
          {"visits", Ecto.UUID.generate()},
          clinic_id: clinic
        )

      assert {:error, error} =
               in_savepoint(fn -> Repo.query!("UPDATE access_events SET actor_role = 'x'") end)

      assert pg_code(error) == :restrict_violation
    end
  end

  describe "record_event/5" do
    test "can be written with no scope at all (e.g. a failed login), but not read back" do
      {:ok, event} =
        as_tester([], fn ->
          Audit.record_event(nil, "login.failure", nil, %{"reason" => "bad_password"},
            ip_hash: "abc"
          )
        end)

      assert %AuditEvent{action: "login.failure", ip_hash: "abc"} = event
      assert as_tester([], fn -> count("audit_events") end) == 0
    end

    test "clinic events are readable only within that clinic" do
      clinic = Ecto.UUID.generate()

      {:ok, _} =
        Audit.record_event(
          doctor_scope([clinic]),
          "membership.end",
          {"memberships", Ecto.UUID.generate()},
          %{"reason" => "left"},
          clinic_id: clinic
        )

      assert as_tester([clinic_ids: [clinic]], fn -> count("audit_events") end) == 1
      assert as_tester([clinic_ids: [Ecto.UUID.generate()]], fn -> count("audit_events") end) == 0
    end

    test "rejects clinical payload in metadata, including nested" do
      assert_raise ArgumentError, ~r/batch_number/, fn ->
        Audit.record_event(nil, "export.csv", nil, %{"filters" => %{"batch_number" => "X1"}})
      end

      assert_raise ArgumentError, ~r/notes/, fn ->
        Audit.record_event(nil, "visit.amend", nil, %{notes: "..."})
      end
    end

    test "validates the action name" do
      assert {:error, changeset} = Audit.record_event(nil, "Login Failed", nil)
      assert errors_on(changeset).action != []
    end

    test "audit events are insert-only" do
      {:ok, _} = Audit.record_event(nil, "login.success", nil)

      assert {:error, error} = in_savepoint(fn -> Repo.query!("DELETE FROM audit_events") end)
      assert pg_code(error) == :restrict_violation
    end
  end

  describe "schema invariants" do
    test "audit tables carry the insert-only triggers" do
      %{rows: rows} =
        Repo.query!("""
        SELECT c.relname FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid
        WHERE t.tgname = c.relname || '_insert_only'
        """)

      tables = List.flatten(rows)
      assert "access_events" in tables
      assert "audit_events" in tables
    end
  end
end
