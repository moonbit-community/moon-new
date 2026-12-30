///|
fn root() -> String {
  @env.get_env_var("MOON_NEW_TEST_ROOT").unwrap_or(@env.current_dir().unwrap())
}

///|
fn windows() -> Bool {
  @path.sep == '\\'
}

///|
struct Sandbox {
  root : String
  env : Map[String, String]
}

///|
async fn Sandbox::new() -> Sandbox {
  let root = @fs.tmpdir(prefix="moon-new-cli-")
  let env : Map[String, String] = Map([])
  for key, value in @env.get_env_vars() {
    // Windows environment keys are case-insensitive, unlike MoonBit map keys.
    env[if windows() { key.to_upper() } else { key }] = value
  }
  env["MOON_HOME"] = root + "/moon-home"
  env["GIT_CONFIG_GLOBAL"] = root + "/gitconfig"
  env.remove("GIT_CONFIG_COUNT")
  env.remove("GIT_TEMPLATE_DIR")
  { root, env, }
}

///|
async fn Sandbox::cleanup(self : Sandbox) -> Unit nocancel {
  if windows() {
    // Git objects are read-only on Windows. async/fs cannot clear that
    // attribute, so use the system's forced directory removal for fixtures.
    @async.protect_from_cancel(() => {
      let result = @process.run(
        "powershell.exe",
        [
          "-NoProfile", "-NonInteractive", "-Command", "$ErrorActionPreference = 'Stop'; Remove-Item -LiteralPath $env:MOON_NEW_TEST_CLEANUP -Recurse -Force",
        ],
        cwd=root(),
        extra_env={ "MOON_NEW_TEST_CLEANUP": self.root },
        stdout=Collect,
        stderr=Collect,
      )
      assert_eq(
        result.exit_code,
        0,
        msg=result.stderr_text() + result.stdout_text(),
      )
    })
  } else {
    @fs.remove(self.root, recursive=true)
  }
}

///|
async test "sandbox cleanup removes read-only files without following directory links" {
  let s = Sandbox::new()
  let outside = @fs.tmpdir(prefix="moon-new-cleanup-")
  defer @fs.remove(outside, recursive=true)
  let file = s.root + "/read-only.txt"
  @fs.write_text(file, "fixture")
  if windows() {
    ignore(checked("attrib.exe", ["+R", file], cwd=root()))
    try @fs.remove(s.root, recursive=true) catch {
      _ => ()
    } noraise {
      _ => fail("expected read-only file deletion to fail on Windows")
    }
  } else {
    @fs.chmod(file, 0o444)
  }
  @fs.write_text(outside + "/keep.txt", "outside")
  ignore(directory_link(outside, s.root + "/link"))
  s.cleanup()
  assert_false(@fs.exists(s.root))
  assert_eq(@fs.read_text(outside + "/keep.txt"), "outside")
}

///|
#derive(Debug)
struct Output {
  status : Int32
  stdout : String
  stderr : String
}

///|
async fn command(
  program : String,
  args : Array[String],
  cwd~ : String,
  env? : Map[String, String],
) -> Output {
  let result = @process.run(
    program,
    args,
    cwd~,
    extra_env=env.unwrap_or(Map([])),
    inherit_env=env is None,
    stdout=Collect,
    stderr=Collect,
  )
  {
    status: result.exit_code,
    stdout: result.stdout_text(),
    stderr: result.stderr_text(),
  }
}

///|
async fn checked(
  program : String,
  args : Array[String],
  cwd~ : String,
) -> String {
  let result = command(program, args, cwd~)
  assert_eq(result.status, 0, msg=result.stderr + result.stdout)
  result.stdout
}

///|
async fn cli_command() -> (String, Array[String]) {
  // Ask Moon for the artifact path instead of relying on the build layout.
  let output = checked(
    "moon",
    ["run", ".", "--target", "wasm", "--build-only"],
    cwd=root(),
  )
  guard @json.parse(output) is { "artifacts_path": [String(artifact)], .. } else {
    fail("expected exactly one CLI artifact")
  }
  // Resolve the runner before tests clear the child PATH to hide Git.
  let executable = if windows() { "moonrun.exe" } else { "moonrun" }
  let separator = if windows() { ";" } else { ":" }
  for directory in @env.get_env_var("PATH").unwrap_or("").split(separator) {
    let path = directory.to_owned() + "/" + executable
    if @fs.exists(path) {
      return (@fs.realpath(path), [artifact, "--"])
    }
  }
  fail("moonrun not found on PATH")
}

///|
async fn Sandbox::run(self : Sandbox, args : Array[String]) -> Output {
  let (program, prefix) = cli_command()
  command(program, prefix + args, cwd=self.root, env=self.env)
}

///|
async fn Sandbox::read(self : Sandbox, path : String) -> String {
  @fs.read_text(self.root + "/" + path)
}

///|
async fn Sandbox::exists(self : Sandbox, path : String) -> Bool {
  @fs.exists(self.root + "/" + path)
}

///|
/// Default projects may emit one extra warning if their README link is skipped.
async fn Sandbox::assert_default_stderr(
  self : Sandbox,
  destination : String,
  output : Output,
  expected~ : String = "",
) -> Unit {
  let directory = self.root + "/" + destination
  if @fs.readdir(directory, include_hidden=true).contains("README.md") {
    assert_true(
      @fs.kind(directory + "/README.md", follow_symlink=false) is SymLink,
    )
    assert_eq(output.stderr, expected)
  } else {
    let link = destination + @path.sep.to_string() + "README.md"
    assert_true(
      output.stderr.has_prefix(
        expected +
        "Warning: Could not create symbolic link " +
        link +
        "; skipping: ",
      ),
      msg=output.stderr,
    )
    assert_eq(
      output.stderr.split("\n").to_array().length(),
      expected.split("\n").to_array().length() + 1,
    )
  }
}

///|
async fn files(directory : String, prefix~ : String = "") -> Array[String] {
  let result = []
  for name in @fs.readdir(directory, include_hidden=true) {
    if name == ".git" {
      continue
    }
    let relative = prefix + name
    if @fs.kind(directory + "/" + name, follow_symlink=false) is Directory {
      result.append(files(directory + "/" + name, prefix=relative + "/"))
    } else {
      result.push(relative)
    }
  }
  result.sort()
  result
}

///|
async fn directory_link(target : String, link : String) -> Bool {
  try {
    @fs.symlink(target~, link, force_symlink=true)
    true
  } catch {
    error =>
      if windows() {
        println("SKIP directory symlinks unavailable: \{error}")
        false
      } else {
        raise error
      }
  }
}

///|
async fn permission(path : String) -> String {
  let system = checked("uname", [], cwd=root())
  let args = if system.trim() == "Darwin" {
    ["-f", "%Lp", path]
  } else {
    ["-c", "%a", path]
  }
  checked("stat", args, cwd=root()).trim().to_owned()
}
