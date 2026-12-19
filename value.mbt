///|
/// XML-RPC `dateTime.iso8601` value (`YYYYMMDDTHH:MM:SS`, no timezone per spec).
#derive(Debug, Eq)
pub struct DateTime {
  year : Int32
  month : Int32
  day : Int32
  hour : Int32
  minute : Int32
  second : Int32
}

///|
fn is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Construct a validated XML-RPC DateTime.
pub fn DateTime::new(
  year : Int32,
  month : Int32,
  day : Int32,
  hour : Int32,
  minute : Int32,
  second : Int32,
) -> DateTime raise XmlRpcError {
  if year < 0 || year > 9999 {
    raise InvalidDateTime("year out of range 0000..9999: \{year}")
  }
  if month < 1 || month > 12 {
    raise InvalidDateTime("month out of range 01..12: \{month}")
  }
  let max_day = days_in_month(year, month)
  if day < 1 || day > max_day {
    raise InvalidDateTime("day out of range 01..\{max_day}: \{day}")
  }
  if hour < 0 || hour > 23 {
    raise InvalidDateTime("hour out of range 00..23: \{hour}")
  }
  if minute < 0 || minute > 59 {
    raise InvalidDateTime("minute out of range 00..59: \{minute}")
  }
  if second < 0 || second > 59 {
    raise InvalidDateTime("second out of range 00..59: \{second}")
  }
  { year, month, day, hour, minute, second, }
}

///|
fn write_padded(buf : StringBuilder, n : Int32, width : Int32) -> Unit {
  let s = n.to_string()
  let pad = width - s.length()
  for i = 0; i < pad; i = i + 1 {
    buf.write_char('0')
  }
  buf.write_string(s)
}

///|
/// Format DateTime as canonical XML-RPC `YYYYMMDDTHH:MM:SS`.
pub fn DateTime::to_iso8601(self : DateTime) -> String {
  let buf = StringBuilder()
  write_padded(buf, self.year, 4)
  write_padded(buf, self.month, 2)
  write_padded(buf, self.day, 2)
  buf.write_char('T')
  write_padded(buf, self.hour, 2)
  buf.write_char(':')
  write_padded(buf, self.minute, 2)
  buf.write_char(':')
  write_padded(buf, self.second, 2)
  buf.to_string()
}

///|
/// Parse a canonical XML-RPC `dateTime.iso8601` literal (`YYYYMMDDTHH:MM:SS`).
pub fn DateTime::parse(s : String) -> DateTime raise XmlRpcError {
  parse_datetime(s)
}

///|
/// XML-RPC value model covering all 6 scalar types and 2 composite types.
#derive(Debug, Eq)
pub enum Value {
  Int(Int32)
  Bool(Bool)
  String(String)
  Double(Double)
  DateTime(DateTime)
  Base64(Bytes)
  Array(Array[Value])
  Struct(Map[String, Value])
}

///|
pub fn Value::int(v : Int32) -> Value {
  Int(v)
}

///|
pub fn Value::bool(v : Bool) -> Value {
  Bool(v)
}

///|
pub fn Value::string(v : String) -> Value {
  String(v)
}

///|
pub fn Value::double(v : Double) -> Value {
  Double(v)
}

///|
pub fn Value::datetime(v : DateTime) -> Value {
  DateTime(v)
}

///|
pub fn Value::base64(v : Bytes) -> Value {
  Base64(v)
}

///|
pub fn Value::array(v : Array[Value]) -> Value {
  Array(v)
}

///|
pub fn Value::struct_(v : Map[String, Value]) -> Value {
  Struct(v)
}

///|
pub fn Value::as_int(self : Value) -> Int32? {
  match self {
    Int(v) => Some(v)
    _ => None
  }
}

///|
pub fn Value::as_bool(self : Value) -> Bool? {
  match self {
    Bool(v) => Some(v)
    _ => None
  }
}

///|
pub fn Value::as_string(self : Value) -> String? {
  match self {
    String(v) => Some(v)
    _ => None
  }
}

///|
pub fn Value::as_double(self : Value) -> Double? {
  match self {
    Double(v) => Some(v)
    _ => None
  }
}

///|
pub fn Value::as_datetime(self : Value) -> DateTime? {
  match self {
    DateTime(v) => Some(v)
    _ => None
  }
}

///|
pub fn Value::as_base64(self : Value) -> Bytes? {
  match self {
    Base64(v) => Some(v)
    _ => None
  }
}

///|
pub fn Value::as_array(self : Value) -> Array[Value]? {
  match self {
    Array(v) => Some(v)
    _ => None
  }
}

///|
pub fn Value::as_struct(self : Value) -> Map[String, Value]? {
  match self {
    Struct(v) => Some(v)
    _ => None
  }
}
