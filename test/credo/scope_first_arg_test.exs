defmodule Asthetix.Credo.ScopeFirstArgTest do
  use Credo.Test.Case

  alias Asthetix.Credo.ScopeFirstArg

  setup_all do
    {:ok, _} = Application.ensure_all_started(:credo)
    :ok
  end

  defp check(code, filename \\ "lib/asthetix/things.ex") do
    code
    |> to_source_file(filename)
    |> run_check(ScopeFirstArg)
  end

  test "flags a public context function without a scope" do
    """
    defmodule Asthetix.Things do
      def list_things(opts), do: opts
    end
    """
    |> check()
    |> assert_issue(fn issue -> assert issue.trigger == "list_things" end)
  end

  test "flags zero-arity public functions" do
    """
    defmodule Asthetix.Things do
      def count, do: 0
    end
    """
    |> check()
    |> assert_issue()
  end

  test "accepts %Scope{}, %Asthetix.Scope{}, bound patterns, scope vars and defaults" do
    """
    defmodule Asthetix.Things do
      alias Asthetix.Scope
      def a(%Scope{} = scope, x), do: {scope, x}
      def b(%Asthetix.Scope{}, x), do: x
      def c(scope, x) when is_map(scope), do: x
      def d(scope_or_nil, x \\\\ 1), do: {scope_or_nil, x}
      def e(_scope), do: :ok
      defp private_helper(x), do: x
    end
    """
    |> check()
    |> refute_issues()
  end

  test "ignores web modules, schemas, and exempt infrastructure" do
    """
    defmodule AsthetixWeb.ThingLive do
      def mount(params), do: params
    end
    """
    |> check("lib/asthetix_web/live/thing_live.ex")
    |> refute_issues()

    """
    defmodule Asthetix.Things.Thing do
      def changeset(attrs), do: attrs
    end
    """
    |> check("lib/asthetix/things/thing.ex")
    |> refute_issues()

    """
    defmodule Asthetix.Repo do
      def scoped(scope, fun), do: {scope, fun}
      def other(x), do: x
    end
    """
    |> check("lib/asthetix/repo.ex")
    |> refute_issues()
  end
end
