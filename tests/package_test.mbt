///|
async test "package assets regenerate, build, and create a runnable project" {
  let repository = root()
  let sandbox = Sandbox::new()
  defer sandbox.cleanup()
  let temporary = sandbox.root
  let build = temporary + "/build"
  ignore(checked("moon", ["package", "--target-dir", build], cwd=repository))
  let archives = @fs.readdir(build + "/publish").filter(name => {
    name.has_suffix(".zip")
  })
  guard archives is [name] else { fail("expected exactly one package archive") }
  let archive = build + "/publish/" + name
  let source = temporary + "/source"
  @fs.mkdir(source)
  // Use the host archive utility; no extra MoonBit dependency is needed.
  if windows() {
    ignore(checked("tar", ["-xf", archive, "-C", source], cwd=repository))
  } else {
    ignore(checked("unzip", ["-q", archive, "-d", source], cwd=repository))
  }
  for name in ["moon.mod", "README.md", "LICENSE"] {
    assert_eq(
      @fs.read_file(source + "/" + name).binary(),
      @fs.read_file(repository + "/" + name).binary(),
      msg=name,
    )
  }
  assert_false(@fs.exists(source + "/moon.work"))
  // The bundled starter's source assets must survive packaging independently
  // of how dev_build rules are written in moon.pkg.
  let inputs = [
    "moon.pkg", "moon.mod", "cmd/main/moon.pkg", "cmd/main/main.mbt", "{{package}}.mbt",
    "{{package}}_test.mbt", "{{package}}_wbtest.mbt", ".githooks/README.md", ".githooks/pre-commit",
    "LICENSE", "README.mbt.md", ".gitignore", ".github/workflows/stable_check.yml",
    "AGENTS.md",
  ]
  for path in inputs {
    assert_eq(
      @fs.read_file(source + "/template/assets/" + path).binary(),
      @fs.read_file(repository + "/template/assets/" + path).binary(),
      msg=path,
    )
  }
  let generated = @fs.readdir(repository + "/template").filter(name => {
    name.has_suffix(".generated.mbt")
  })
  assert_eq(generated.length(), inputs.length())
  for name in generated {
    let relative = "/template/" + name
    assert_eq(
      @fs.read_file(source + relative).binary(),
      @fs.read_file(repository + relative).binary(),
      msg=name,
    )
    @fs.remove(source + relative)
  }
  let version_source = @fs.read_file(source + "/version.mbt").text()
  assert_eq(version_source, @fs.read_file(repository + "/version.mbt").text())
  @fs.remove(source + "/version.mbt")
  assert_false(@fs.exists(source + "/tests"))
  assert_false(@fs.exists(source + "/_build"))
  ignore(checked("moon", ["build", "--target", "wasm"], cwd=source))
  for name in generated {
    let relative = "/template/" + name
    assert_eq(
      @fs.read_file(source + relative).binary(),
      @fs.read_file(repository + relative).binary(),
      msg=name,
    )
  }
  let artifact = source + "/_build/wasm/debug/build/moon-new.wasm"
  assert_true(@fs.exists(artifact))
  assert_eq(@fs.read_file(source + "/version.mbt").text(), version_source)
  for flag in ["--version", "-V"] {
    let version = checked("moonrun", [artifact, "--", flag], cwd=temporary).trim()
    assert_eq(version_source, "const MODULE_VERSION = \"\{version}\"\n")
  }
  let destination = temporary + "/generated"
  ignore(
    checked(
      "moonrun",
      [artifact, "--", destination, "--user", "tester", "--quiet"],
      cwd=temporary,
    ),
  )
  ignore(checked("moon", ["check", "--deny-warn"], cwd=destination))
  ignore(checked("git", ["add", "."], cwd=destination))
  ignore(checked("moon", ["fmt"], cwd=destination))
  ignore(checked("git", ["diff", "--exit-code"], cwd=destination))
  ignore(checked("moon", ["test"], cwd=destination))
  assert_eq(
    checked("moon", ["run", "cmd/main"], cwd=destination).trim().to_owned(),
    "Hello",
  )
}
