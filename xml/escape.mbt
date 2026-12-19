///|
/// Escape text content for XML 1.0 character data.
/// Also escapes CR (`\r`) as `&#13;` so round-tripping preserves carriage returns
/// across XML 1.0 line-ending normalization.
pub fn escape_text(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    match c {
      '&' => buf.write_string("&amp;")
      '<' => buf.write_string("&lt;")
      '>' => buf.write_string("&gt;")
      '\r' => buf.write_string("&#13;")
      _ => buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// Escape text content for XML attribute values enclosed in double quotes.
pub fn escape_attr(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    match c {
      '&' => buf.write_string("&amp;")
      '<' => buf.write_string("&lt;")
      '>' => buf.write_string("&gt;")
      '"' => buf.write_string("&quot;")
      '\'' => buf.write_string("&apos;")
      '\r' => buf.write_string("&#13;")
      _ => buf.write_char(c)
    }
  }
  buf.to_string()
}
