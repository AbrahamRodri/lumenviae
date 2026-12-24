defmodule Signup.WallTest do
  @moduledoc """
  The wall between Signup and Lumen Viae, so the module can be lifted into
  its own app (see `Signup`):

    1. Nothing in `lib/signup/` or `lib/signup_web/` names a Lumen Viae
       module, except the seams: `Signup.Host` and `SignupWeb.Host`.
    2. Nothing outside `lib/signup/` names a Signup resource or anything
       beneath one: pages and the host call the `Signup` domain.
    3. Nothing in Signup touches the Repo directly: data goes through the
       resources' actions.

  Like `LumenViae.Rosary.ContextRulesTest`, it reads source files;
  documentation and whole-line comments do not count.
  """
  use ExUnit.Case, async: true

  @seams ["lib/signup/host.ex", "lib/signup_web/host.ex"]

  defp files(globs), do: Enum.flat_map(globs, &Path.wildcard/1)

  defp source(path) do
    path
    |> File.read!()
    |> String.replace(~r/@(moduledoc|doc|typedoc|shortdoc)\s+"""[\s\S]*?"""/, "")
    |> String.replace(~r/@(moduledoc|doc)\s+"[^"\n]*"/, "")
    |> String.replace(~r/^\s*#.*$/m, "")
  end

  defp signup_files do
    files(
      ~w(lib/signup.ex lib/signup/**/*.ex lib/signup_web.ex lib/signup_web/**/*.ex lib/signup_web/**/*.heex)
    )
  end

  test "1: Signup names no Lumen Viae module outside its two seams" do
    offenders =
      for path <- signup_files(),
          path not in @seams,
          [name] <- Regex.scan(~r/\bLumenViae(?:Web)?(?:\.[A-Z]\w*)*/, source(path)),
          do: "#{path} -> #{name}"

    assert offenders == [],
           "Go through Signup.Host or SignupWeb.Host:\n" <> Enum.join(offenders, "\n")
  end

  @resources ~w(Contact Event Registration)

  test "2: nothing outside lib/signup/ names a Signup resource" do
    pattern = ~r/\bSignup\.(#{Enum.join(@resources, "|")})\b/

    offenders =
      for path <- files(~w(lib/**/*.ex lib/**/*.heex)),
          not (path == "lib/signup.ex" or String.starts_with?(path, "lib/signup/")),
          [name | _] <- Regex.scan(pattern, source(path)),
          do: "#{path} -> #{name}"

    assert offenders == [], "Call the Signup domain instead:\n" <> Enum.join(offenders, "\n")
  end

  test "3: Signup never touches the Repo" do
    offenders =
      for path <- signup_files(),
          path not in @seams,
          Regex.match?(~r/\bRepo\.|\bEcto\.Query\b|\bimport Ecto/, source(path)),
          do: path

    assert offenders == []
  end

  test "the scanners see what they should" do
    path =
      Path.join(System.tmp_dir!(), "signup_wall_probe_#{System.unique_integer([:positive])}.ex")

    File.write!(
      path,
      ~s|@moduledoc """\nLumenViae.Repo\n"""\n# LumenViae.Rosary\nLumenViae.Rosary.list!()\n|
    )

    on_exit(fn -> File.rm(path) end)

    assert [_] = Regex.scan(~r/\bLumenViae(?:Web)?(?:\.[A-Z]\w*)*/, source(path))
  end
end
