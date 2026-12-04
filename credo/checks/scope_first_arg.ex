defmodule Asthetix.Credo.ScopeFirstArg do
  @moduledoc false

  use Credo.Check,
    id: "AX0001",
    base_priority: :high,
    category: :design,
    param_defaults: [
      exempt_modules: [
        Asthetix,
        # Authentication boundary: runs before a scope exists (spec 03 §1).
        Asthetix.Accounts,
        Asthetix.Application,
        Asthetix.DbGuard,
        Asthetix.Mailer,
        Asthetix.Migration,
        Asthetix.Repo,
        Asthetix.Schema,
        Asthetix.Scope
      ]
    ],
    explanations: [
      check: """
      Every public function of an Asthetix context module (`Asthetix.<Context>`
      in lib/asthetix/) must take `%Asthetix.Scope{}` as its first argument
      (CLAUDE.md rule 1, spec 01 §4). Tenant data must never be reachable
      without a scope.

      Accepted first parameters: `%Scope{}`, `%Asthetix.Scope{}` (optionally
      bound with `=`), or a variable named `scope`, `_scope` or `scope_or_nil`.
      """,
      params: [exempt_modules: "Infrastructure modules the rule doesn't apply to."]
    ]

  alias Credo.Code
  alias Credo.IssueMeta
  alias Credo.SourceFile

  @scope_vars [:scope, :_scope, :scope_or_nil]

  @impl true
  def run(%SourceFile{filename: filename} = source_file, params) do
    if context_file?(filename) do
      issue_meta = IssueMeta.for(source_file, params)
      exempt = Params.get(params, :exempt_modules, __MODULE__)
      Code.prewalk(source_file, &traverse(&1, &2, issue_meta, exempt), [])
    else
      []
    end
  end

  defp context_file?(filename) do
    path = String.replace(filename, "\\", "/")
    String.contains?(path, "lib/asthetix/") and not String.contains?(path, "lib/asthetix_web/")
  end

  defp traverse({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]} = ast, issues, meta, exempt) do
    module = Module.concat(parts)

    if context_module?(parts) and module not in exempt do
      {ast, issues ++ check_body(body, meta)}
    else
      {ast, issues}
    end
  end

  defp traverse(ast, issues, _meta, _exempt), do: {ast, issues}

  defp context_module?([:Asthetix, _context]), do: true
  defp context_module?(_), do: false

  defp check_body({:__block__, _, exprs}, meta), do: Enum.flat_map(exprs, &check_def(&1, meta))
  defp check_body(expr, meta), do: check_def(expr, meta)

  defp check_def({:def, def_meta, [head | _]}, meta) do
    {name, args} = name_and_args(head)

    cond do
      name |> Atom.to_string() |> String.starts_with?("__") -> []
      scoped_first_arg?(args) -> []
      true -> [issue(meta, name, def_meta[:line])]
    end
  end

  defp check_def(_, _meta), do: []

  defp name_and_args({:when, _, [call | _]}), do: name_and_args(call)
  defp name_and_args({name, _, args}) when is_atom(name) and is_list(args), do: {name, args}
  defp name_and_args({name, _, _}) when is_atom(name), do: {name, []}

  defp scoped_first_arg?([first | _]), do: scope_param?(first)
  defp scoped_first_arg?(_), do: false

  defp scope_param?({:\\, _, [param, _default]}), do: scope_param?(param)
  defp scope_param?({:=, _, [left, right]}), do: scope_param?(left) or scope_param?(right)
  defp scope_param?({:%, _, [{:__aliases__, _, [:Scope]}, _]}), do: true
  defp scope_param?({:%, _, [{:__aliases__, _, [:Asthetix, :Scope]}, _]}), do: true
  defp scope_param?({var, _, ctx}) when var in @scope_vars and is_atom(ctx), do: true
  defp scope_param?(_), do: false

  defp issue(meta, name, line) do
    format_issue(meta,
      message: "Public context function `#{name}` must take %Asthetix.Scope{} as its first argument.",
      trigger: Atom.to_string(name),
      line_no: line
    )
  end
end
