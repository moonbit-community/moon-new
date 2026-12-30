///|
async test "create an absent destination and preserve the default project contents" {
  let parent = @fs.tmpdir(prefix="moon-new-test-")
  defer @fs.remove(parent, recursive=true)
  let destination = parent + "/hello"
  let result = @project.create(destination, user="tester")
  assert_eq(result.username, "tester")
  assert_eq(result.name, "hello")
  assert_eq(@fs.read_text(destination + "/README.mbt.md"), "# tester/hello")
  assert_true(
    @fs.read_text(destination + "/cmd/main/main.mbt").contains(
      "println(\"Hello\")",
    ),
  )
  assert_true(@fs.exists(destination + "/hello_test.mbt"))
}

///|
async test "invalid names fail before creating directories" {
  let parent = @fs.tmpdir(prefix="moon-new-invalid-")
  defer @fs.remove(parent, recursive=true)
  let destination = parent + "/output"
  try @project.create(destination, user="bad/user") catch {
    _ => ()
  } noraise {
    _ => fail("Expected invalid username to fail")
  }
  assert_false(@fs.exists(destination))
}
