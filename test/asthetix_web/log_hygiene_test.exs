defmodule AsthetixWeb.LogHygieneTest do
  use ExUnit.Case, async: true

  alias AsthetixWeb.ErrorFilter

  describe "Phoenix parameter filtering" do
    test "personal and secret params are filtered from logs" do
      filtered =
        Phoenix.Logger.filter_values(%{
          "user" => %{"email" => "a@b.pt", "password" => "x", "full_name" => "Ana"},
          "patient" => %{"nif" => "123", "phone" => "9", "notes" => "n", "batch_number" => "B1"},
          "_csrf_token" => "t",
          "page" => "2"
        })

      assert filtered["user"] == %{
               "email" => "[FILTERED]",
               "password" => "[FILTERED]",
               "full_name" => "[FILTERED]"
             }

      assert Enum.all?(Map.values(filtered["patient"]), &(&1 == "[FILTERED]"))
      assert filtered["_csrf_token"] == "[FILTERED]"
      assert filtered["page"] == "2"
    end
  end

  describe "ErrorFilter" do
    test "keeps only non-identifying context" do
      context = %{
        "request.method" => "GET",
        "request.path" => "/users/log-in/X3k9cF8tYm9yZWQtdG9rZW4tZm9yLXRlc3Rz",
        "request.query" => "email=a@b.pt",
        "request.params" => %{"email" => "a@b.pt"},
        "request.headers" => %{"user-agent" => "x"},
        "request.ip" => "1.2.3.4",
        "live_view.view" => "AsthetixWeb.UserLive.Login",
        "live_view.event_params" => %{"email" => "a@b.pt"},
        "live_view.uri" => "http://x/?email=a@b.pt"
      }

      assert ErrorFilter.sanitize(context) == %{
               "request.method" => "GET",
               "request.path" => "/users/log-in/[REDACTED]",
               "live_view.view" => "AsthetixWeb.UserLive.Login"
             }
    end

    test "UUIDs in paths are kept (they identify records, not people)" do
      path = "/clinics/0193a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b/visits"
      assert ErrorFilter.redact_path(path) == path
    end
  end
end
