///|
/// Day-of-week enumeration (Monday = 1 .. Sunday = 7, ISO 8601 convention).
#derive(Debug, Eq)
pub(all) enum Weekday {
  Monday
  Tuesday
  Wednesday
  Thursday
  Friday
  Saturday
  Sunday
}

///|
/// Return the ISO 8601 weekday number (1 = Monday .. 7 = Sunday).
pub fn Weekday::to_iso_number(self : Weekday) -> Int32 {
  match self {
    Monday => 1
    Tuesday => 2
    Wednesday => 3
    Thursday => 4
    Friday => 5
    Saturday => 6
    Sunday => 7
  }
}

///|
/// Return the English 3-letter abbreviation of the weekday.
pub fn Weekday::short_name(self : Weekday) -> String {
  match self {
    Monday => "Mon"
    Tuesday => "Tue"
    Wednesday => "Wed"
    Thursday => "Thu"
    Friday => "Fri"
    Saturday => "Sat"
    Sunday => "Sun"
  }
}

///|
/// Return the English full name of the weekday.
pub fn Weekday::full_name(self : Weekday) -> String {
  match self {
    Monday => "Monday"
    Tuesday => "Tuesday"
    Wednesday => "Wednesday"
    Thursday => "Thursday"
    Friday => "Friday"
    Saturday => "Saturday"
    Sunday => "Sunday"
  }
}

///|
/// Convert a proleptic Gregorian calendar date `(year, month, day)` to days
/// since the Unix epoch `1970-01-01` using Howard Hinnant's civil-from-days
/// inverse algorithm.
fn days_from_civil(year : Int32, month : Int32, day : Int32) -> Int64 {
  let y = (if month <= 2 { year - 1 } else { year }).to_int64()
  let era = (if y >= 0L { y } else { y - 399L }) / 400L
  let yoe = y - era * 400L
  let m = month.to_int64()
  let d = day.to_int64()
  let doy = (153L * (if m > 2L { m - 3L } else { m + 9L }) + 2L) / 5L + d - 1L
  let doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
  era * 146097L + doe - 719468L
}

///|
/// Convert days since `1970-01-01` back into proleptic Gregorian `(year, month, day)`.
fn civil_from_days(z_in : Int64) -> (Int32, Int32, Int32) {
  let z = z_in + 719468L
  let era = (if z >= 0L { z } else { z - 146096L }) / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = doy - (153L * mp + 2L) / 5L + 1L
  let m = if mp < 10L { mp + 3L } else { mp - 9L }
  let final_y = if m <= 2L { y + 1L } else { y }
  (final_y.to_int(), m.to_int(), d.to_int())
}

///|
/// Convert this `DateTime` to signed seconds since `1970-01-01T00:00:00` (UTC-naive).
pub fn DateTime::to_unix_seconds(self : DateTime) -> Int64 {
  let days = days_from_civil(self.year, self.month, self.day)
  days * 86400L +
  self.hour.to_int64() * 3600L +
  self.minute.to_int64() * 60L +
  self.second.to_int64()
}

///|
/// Construct a `DateTime` from signed seconds since `1970-01-01T00:00:00`.
/// Raises `InvalidDateTime` if the resulting year falls outside `0000..=9999`.
pub fn DateTime::from_unix_seconds(secs : Int64) -> DateTime raise XmlRpcError {
  let mut days = secs / 86400L
  let mut rem = secs % 86400L
  if rem < 0L {
    rem += 86400L
    days -= 1L
  }
  let (year, month, day) = civil_from_days(days)
  let hour = (rem / 3600L).to_int()
  let minute = (rem % 3600L / 60L).to_int()
  let second = (rem % 60L).to_int()
  DateTime::new(year, month, day, hour, minute, second)
}

///|
/// Return a new `DateTime` shifted by `delta_seconds` (positive or negative).
pub fn DateTime::add_seconds(
  self : DateTime,
  delta_seconds : Int64,
) -> DateTime raise XmlRpcError {
  DateTime::from_unix_seconds(self.to_unix_seconds() + delta_seconds)
}

///|
/// Return a new `DateTime` shifted by `delta_days` (positive or negative).
pub fn DateTime::add_days(
  self : DateTime,
  delta_days : Int32,
) -> DateTime raise XmlRpcError {
  self.add_seconds(delta_days.to_int64() * 86400L)
}

///|
/// Return the signed difference `self - other` in seconds.
pub fn DateTime::diff_seconds(self : DateTime, other : DateTime) -> Int64 {
  self.to_unix_seconds() - other.to_unix_seconds()
}

///|
/// Return the 1-based ordinal day of the year (`1..=366`).
pub fn DateTime::day_of_year(self : DateTime) -> Int32 {
  let mut total = 0
  for m = 1; m < self.month; m = m + 1 {
    total += days_in_month(self.year, m)
  }
  total + self.day
}

///|
/// Return whether this `DateTime`'s year is a leap year.
pub fn DateTime::is_leap_year(self : DateTime) -> Bool {
  is_leap_year(self.year)
}

///|
/// Return the ISO 8601 weekday for this `DateTime`.
pub fn DateTime::weekday(self : DateTime) -> Weekday {
  // 1970-01-01 was Thursday (index 3 when Monday = 0)
  let days = days_from_civil(self.year, self.month, self.day)
  let mut idx = ((days + 3L) % 7L).to_int()
  if idx < 0 {
    idx += 7
  }
  match idx {
    0 => Monday
    1 => Tuesday
    2 => Wednesday
    3 => Thursday
    4 => Friday
    5 => Saturday
    _ => Sunday
  }
}

///|
/// Format as extended ISO 8601 (`YYYY-MM-DDTHH:MM:SS`) for logging/JSON interop.
pub fn DateTime::to_extended_iso8601(self : DateTime) -> String {
  let buf = StringBuilder()
  write_padded(buf, self.year, 4)
  buf.write_char('-')
  write_padded(buf, self.month, 2)
  buf.write_char('-')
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
/// Parse an extended ISO 8601 string (`YYYY-MM-DDTHH:MM:SS`) into a `DateTime`.
/// Note: XML-RPC wire format strictly requires `YYYYMMDDTHH:MM:SS`; this helper
/// is intended for application/JSON bridge conversion.
pub fn DateTime::parse_extended(s : String) -> DateTime raise XmlRpcError {
  let chars = s.to_array()
  if chars.length() != 19 {
    raise InvalidDateTime(
      "extended ISO 8601 dateTime must be 19 chars (YYYY-MM-DDTHH:MM:SS), got '\{s}'",
    )
  }
  if chars[4] != '-' ||
    chars[7] != '-' ||
    chars[10] != 'T' ||
    chars[13] != ':' ||
    chars[16] != ':' {
    raise InvalidDateTime("invalid separators in extended dateTime: '\{s}'")
  }
  let year = parse_fixed_digits(chars, 0, 4, s)
  let month = parse_fixed_digits(chars, 5, 2, s)
  let day = parse_fixed_digits(chars, 8, 2, s)
  let hour = parse_fixed_digits(chars, 11, 2, s)
  let minute = parse_fixed_digits(chars, 14, 2, s)
  let second = parse_fixed_digits(chars, 17, 2, s)
  DateTime::new(year, month, day, hour, minute, second)
}

///|
/// Return the date portion formatted as `YYYY-MM-DD`.
pub fn DateTime::date_string(self : DateTime) -> String {
  let buf = StringBuilder()
  write_padded(buf, self.year, 4)
  buf.write_char('-')
  write_padded(buf, self.month, 2)
  buf.write_char('-')
  write_padded(buf, self.day, 2)
  buf.to_string()
}

///|
/// Return the time portion formatted as `HH:MM:SS`.
pub fn DateTime::time_string(self : DateTime) -> String {
  let buf = StringBuilder()
  write_padded(buf, self.hour, 2)
  buf.write_char(':')
  write_padded(buf, self.minute, 2)
  buf.write_char(':')
  write_padded(buf, self.second, 2)
  buf.to_string()
}

///|
/// Return a `DateTime` clamped to `[min_dt, max_dt]`.
pub fn DateTime::clamp(
  self : DateTime,
  min_dt : DateTime,
  max_dt : DateTime,
) -> DateTime {
  if self < min_dt {
    min_dt
  } else if self > max_dt {
    max_dt
  } else {
    self
  }
}

///|
/// Check whether `self` falls within the inclusive range `[start, end]`.
pub fn DateTime::is_between(
  self : DateTime,
  start : DateTime,
  end : DateTime,
) -> Bool {
  self >= start && self <= end
}

///|
/// Return the start of the day (`HH:MM:SS = 00:00:00`) for this `DateTime`.
pub fn DateTime::start_of_day(self : DateTime) -> DateTime {
  {
    year: self.year,
    month: self.month,
    day: self.day,
    hour: 0,
    minute: 0,
    second: 0,
  }
}

///|
/// Return the end of the day (`HH:MM:SS = 23:59:59`) for this `DateTime`.
pub fn DateTime::end_of_day(self : DateTime) -> DateTime {
  {
    year: self.year,
    month: self.month,
    day: self.day,
    hour: 23,
    minute: 59,
    second: 59,
  }
}

///|
/// Return the number of days in this `DateTime`'s month (`28..=31`).
pub fn DateTime::days_in_current_month(self : DateTime) -> Int32 {
  days_in_month(self.year, self.month)
}

///|
/// Check whether two `DateTime` values fall on the same calendar day.
pub fn DateTime::is_same_date(self : DateTime, other : DateTime) -> Bool {
  self.year == other.year && self.month == other.month && self.day == other.day
}
