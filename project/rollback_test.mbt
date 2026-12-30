///|
async test "a real file creation failure removes output and newly created ancestors" {
  let parent = @fs.tmpdir(prefix="moon-new-rollback-")
  defer @fs.remove(parent, recursive=true)
  // The name passes validation but exceeds the host's filename component limit.
  // Earlier template entries have already created files and directories.
  try
    @project.create(
      parent + "/new/ancestors/project",
      user="tester",
      name="a".repeat(1024),
    )
  catch {
    error => assert_true(error is @os_error.OsError(_))
  } noraise {
    _ => fail("Expected file creation to fail")
  }
  assert_eq(@fs.readdir(parent, include_hidden=true), [])
}

///|
async test "a real file creation failure retains an originally empty destination" {
  let destination = @fs.tmpdir(prefix="moon-new-empty-")
  defer @fs.remove(destination, recursive=true)
  try @project.create(destination, user="tester", name="a".repeat(1024)) catch {
    error => assert_true(error is @os_error.OsError(_))
  } noraise {
    _ => fail("Expected file creation to fail")
  }
  assert_true(@fs.kind(destination) is Directory)
  assert_eq(@fs.readdir(destination, include_hidden=true), [])
}
