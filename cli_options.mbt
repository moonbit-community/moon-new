///|
const DESTINATION_ARG = "PATH"

///|
priv enum OptionValue {
  Flag
  Text
  Directory
}

///|
priv struct CliOption {
  long : String
  short : Char?
  about : String
  value : OptionValue
}

///|
fn CliOption::CliOption(
  long : String,
  about : String,
  short? : Char,
  value~ : OptionValue = Text,
) -> CliOption {
  { long, short, about, value, }
}

///|
fn cli_options() -> Array[CliOption] {
  [
    CliOption("quiet", "Hide success output", short='q', value=Flag),
    CliOption(
      "template",
      "Public HTTPS URL, local Git repository, or GitHub owner/repo",
      value=Directory,
    ),
    CliOption("subdir", "Template subdirectory within the repository"),
    CliOption("branch", "Select a branch"),
    CliOption("tag", "Select a tag"),
    CliOption("rev", "Select a full commit hash"),
    CliOption("user", "Module username"),
    CliOption("name", "Project name"),
  ]
}

///|
/// Moon queries this description from the SDK generator when it builds shell
/// completion scripts. Help and version flags are supplied by both parsers.
fn completion_spec(options : Array[CliOption]) -> Json {
  {
    "version": MODULE_VERSION,
    "destination": DESTINATION_ARG,
    "options": options.map(option => {
      let short = match option.short {
        Some(short) => Json::string(short.to_string())
        None => Json::null()
      }
      let spec : Json = {
        "long": option.long,
        "short": short,
        "about": option.about,
        "value": match option.value {
          Flag => "flag"
          Text => "text"
          Directory => "directory"
        },
      }
      spec
    }),
  }
}
