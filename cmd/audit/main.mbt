///|
fn finish_error(issue : Issue) -> Unit {
  println(issue.response().stringify())
  @env.exit(2)
}

///|
fn run_args(args : ArrayView[String]) -> Unit raise Issue {
  match args {
    ["--help"] => {
      let help =
        #|MatchScope audit
        #|  --json TEXT    Read a JSON request from one argument (all targets)
        #|  --file PATH    Read a UTF-8 JSON file (native and wasm)
        #|  --stdin        Read UTF-8 JSON up to EOF (native and wasm)
        #|Required fields are left, right, edges. Optional fields are rules and repair.
        #|See docs/cli.md and examples/runners.json.
      println(help)
    }
    ["--json", text] => println(audit(text).stringify())
    ["--stdin"] | ["--file", _] =>
      raise Issue(
        "unsupported_input", "$", "Use --json or select the native or wasm target",
      )
    _ => raise Issue("usage", "$", "Use --help for supported input modes")
  }
}

///|
#cfg(any(target="native", target="wasm"))
async fn read_stream(reader : &@io.BinaryReader) -> String raise Issue {
  let buffer = @buffer.Buffer()
  while true {
    let next = reader.read() catch {
      _ => raise Issue("read_failed", "$", "Cannot read the input stream")
    }
    guard next is Some(chunk) else { break }
    if chunk.length() > MAX_BYTES - buffer.length() {
      raise Issue("input_too_large", "$", "Input exceeds 1 MiB")
    }
    buffer.write_bytesview(chunk)
  }
  @utf8.decode(buffer.to_bytes(), ignore_bom=true) catch {
    _ => raise Issue("invalid_utf8", "$", "Expected UTF-8 input")
  }
}

///|
#cfg(any(target="native", target="wasm"))
async fn run_io(args : ArrayView[String]) -> Unit raise Issue {
  let text = match args {
    ["--stdin"] => read_stream(@stdio.stdin)
    ["--file", path] => {
      let file = @fs.open(path, mode=ReadOnly) catch {
        _ => raise Issue("read_failed", "$", "Cannot open the input file")
      }
      defer file.close()
      read_stream(file)
    }
    _ => return run_args(args)
  }
  println(audit(text).stringify())
}

///|
#cfg(any(target="native", target="wasm"))
async fn main {
  run_io(@env.args()[1:]) catch {
    issue => finish_error(issue)
  }
}

///|
#cfg(target="wasm-gc")
fn main {
  run_args(@env.args()[1:]) catch {
    issue => finish_error(issue)
  }
}

///|
#cfg(target="js")
fn main {
  // Node prefixes arguments with the runtime and script paths.
  run_args(@env.args()[2:]) catch {
    issue => finish_error(issue)
  }
}
