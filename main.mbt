///|
fn main {
  let options = cli_options()
  if @env.args() is [_, "--completion-spec"] {
    @stdio.stdout.text.write(completion_spec(options).stringify() + "\n")
    return
  }
  let command = @argparse.Command(
    "moon-new",
    about="Create a MoonBit project from the default template or a Git repository.",
    version=MODULE_VERSION,
    flags=options.filter_map(option => {
      guard option.value is Flag else { return None }
      Some(
        FlagArg(
          option.long,
          short?=option.short,
          long=option.long,
          about=option.about,
        ),
      )
    }),
    options=options.filter_map(option => {
      guard !(option.value is Flag) else { return None }
      Some(
        OptionArg(
          option.long,
          short?=option.short,
          long=option.long,
          about=option.about,
        ),
      )
    }),
    positionals=[
      PositionArg(DESTINATION_ARG, num_args=@argparse.ValueRange::single()),
    ],
  )
  let matches = command.parse() catch {
    error => {
      @stdio.stderr.text.write("Error: \{error}\n")
      @env.exit(2)
    }
  }
  let destination = matches.values[DESTINATION_ARG][0]
  let user = matches.values.get("user").map(values => values[0])
  let name = matches.values.get("name").map(values => values[0])
  let template = matches.values.get("template").map(values => values[0])
  let subdir = matches.values.get("subdir").map(values => values[0])
  let branch = matches.values.get("branch").map(values => values[0])
  let tag = matches.values.get("tag").map(values => values[0])
  let rev = matches.values.get("rev").map(values => values[0])
  let selectors = [branch, tag, rev].filter(value => value is Some(_)).length()
  if selectors > 1 || (template is None && (selectors > 0 || subdir is Some(_))) {
    @stdio.stderr.text.write(
      "Error: --branch, --tag and --rev are mutually exclusive; repository options require --template\n",
    )
    @env.exit(2)
  }
  let quiet = matches.flags.get("quiet").unwrap_or(false)
  let warnings : Array[String] = []
  let result = Ok(
    @project.create(
      destination,
      user?,
      name?,
      template?,
      subdir?,
      branch?,
      tag?,
      rev?,
      warnings~,
    ),
  ) catch {
    error => Err(error)
  }
  for warning in warnings {
    @stdio.stderr.text.write("Warning: \{warning}\n")
  }
  let result = match result {
    Ok(project) => project
    Err(error) => {
      let cause = match error {
        @io.ReaderError::TransportError(inner, ..)
        | @io.WriterError::TransportError(inner, ..) => inner
        _ => error
      }
      match cause {
        @os_error.OsError(_, ..) =>
          @stdio.stderr.text.write(
            "Error: Could not create project at \{destination}.\nCaused by: \{cause}\n",
          )
        _ => @stdio.stderr.text.write("Error: \{error}\n")
      }
      @env.exit(1)
    }
  }
  if !quiet {
    if result.git_initialized {
      @stdio.stdout.text.write(
        "Initialized empty Git repository in \{destination}/.git/\n",
      )
    }
    @stdio.stdout.text.write(
      "Created \{result.username}/\{result.name} at \{destination}\n",
    )
  }
}
