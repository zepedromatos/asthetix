# Credo config. The project-specific check lives in credo/checks/ and is compiled
# with the project in :dev and :test (see elixirc_paths in mix.exs).
%{
  configs: [
    %{
      name: "default",
      files: %{
        included: ["lib/", "test/", "config/", "priv/repo/", "credo/"],
        excluded: [~r"/_build/", ~r"/deps/"]
      },
      strict: true,
      checks: %{
        extra: [
          {Asthetix.Credo.ScopeFirstArg, []}
        ]
      }
    }
  ]
}
