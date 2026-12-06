namespace toki;

import std;
import os;
import .format;
import .tz;

let NS_PER_US: i64 = 1000;
let NS_PER_MS: i64 = 1000000;
let NS_PER_SEC: i64 = 1000000000;
let NS_PER_MIN: i64 = 60000000000;
let NS_PER_HOUR: i64 = 3600000000000;
let NS_PER_DAY: i64 = 86400000000000;
let SEC_PER_MIN: i64 = 60;
let SEC_PER_HOUR: i64 = 3600;
let SEC_PER_DAY: i64 = 86400;

struct Duration {
    ns: i64 = 0,
}

fn ns(v: i64) -> Duration { return Duration { ns: v }; }
fn us(v: i64) -> Duration { return Duration { ns: v * NS_PER_US }; }
fn ms(v: i64) -> Duration { return Duration { ns: v * NS_PER_MS }; }
fn secs(v: i64) -> Duration { return Duration { ns: v * NS_PER_SEC }; }
fn mins(v: i64) -> Duration { return Duration { ns: v * NS_PER_MIN }; }
fn hours(v: i64) -> Duration { return Duration { ns: v * NS_PER_HOUR }; }
fn days(v: i64) -> Duration { return Duration { ns: v * NS_PER_DAY }; }

fn duration_ns(ns: i64) -> Duration { return Duration { ns: ns }; }
fn duration_us(us: i64) -> Duration { return Duration { ns: us * NS_PER_US }; }
fn duration_ms(ms: i64) -> Duration { return Duration { ns: ms * NS_PER_MS }; }
fn duration_secs(s: i64) -> Duration { return Duration { ns: s * NS_PER_SEC }; }
fn duration_mins(m: i64) -> Duration { return Duration { ns: m * NS_PER_MIN }; }
fn duration_hours(h: i64) -> Duration { return Duration { ns: h * NS_PER_HOUR }; }
fn duration_days(d: i64) -> Duration { return Duration { ns: d * NS_PER_DAY }; }

fn to_ns(d: Duration) -> i64 { return d.ns; }
fn to_us(d: Duration) -> i64 { return d.ns / NS_PER_US; }
fn to_ms(d: Duration) -> i64 { return d.ns / NS_PER_MS; }
fn to_secs(d: Duration) -> i64 { return d.ns / NS_PER_SEC; }
fn to_secs_f64(d: Duration) -> f64 { return (d.ns as f64) / NS_PER_SEC; }

fn add(a: Duration, b: Duration) -> Duration { return Duration { ns: a.ns + b.ns }; }
fn sub(a: Duration, b: Duration) -> Duration { return Duration { ns: a.ns - b.ns }; }
fn neg(d: Duration) -> Duration { return Duration { ns: -d.ns }; }
fn abs(d: Duration) -> Duration { return Duration { ns: if d.ns < 0 { -d.ns } else { d.ns } }; }
fn mul(d: Duration, factor: i64) -> Duration { return Duration { ns: d.ns * factor }; }
fn div(d: Duration, divisor: i64) -> Duration { return Duration { ns: d.ns / divisor }; }
fn is_zero(d: Duration) -> bool { return d.ns == 0; }
fn cmp(a: Duration, b: Duration) -> i64 {
    if a.ns < b.ns { return -1; }
    if a.ns > b.ns { return 1; }
    return 0;
}

struct Instant {
    ns: i64 = 0,
}

fn now_monotonic() -> Instant { return Instant { ns: clock_ns() }; }
fn elapsed(t: Instant) -> Duration { return Duration { ns: clock_ns() - t.ns }; }
fn duration_since(later: Instant, earlier: Instant) -> Duration { return Duration { ns: later.ns - earlier.ns }; }
fn add(t: Instant, d: Duration) -> Instant { return Instant { ns: t.ns + d.ns }; }
fn sub(t: Instant, d: Duration) -> Instant { return Instant { ns: t.ns - d.ns }; }

struct Date {
    year: i32 = 1970,
    month: u8 = 1,
    day: u8 = 1,
}

struct Time {
    hour: u8 = 0,
    minute: u8 = 0,
    second: u8 = 0,
    nanosecond: i32 = 0,
}

struct DateTime {
    year: i32 = 1970,
    month: u8 = 1,
    day: u8 = 1,
    hour: u8 = 0,
    minute: u8 = 0,
    second: u8 = 0,
    nanosecond: i32 = 0,
    offset_sec: i32 = 0,
}

fn is_leap_year(year: i32) -> bool {
    let y = year as i64;
    return (y % 4 == 0 && y % 100 != 0) || (y % 400 == 0);
}

fn days_in_month(year: i32, month: i64) -> i64 {
    if month == 1 || month == 3 || month == 5 || month == 7 || month == 8 || month == 10 || month == 12 {
        return 31;
    }
    if month == 4 || month == 6 || month == 9 || month == 11 {
        return 30;
    }
    if month == 2 {
        return if is_leap_year(year) { 29 } else { 28 };
    }
    return 0;
}

fn floor_div(a: i64, b: i64) -> i64 {
    var q = a / b;
    let r = a - q * b;
    if r != 0 && ((r < 0 && b > 0) || (r > 0 && b < 0)) { q -= 1; }
    return q;
}

fn floor_mod(a: i64, b: i64) -> i64 {
    return a - floor_div(a, b) * b;
}

// Howard Hinnant's civil calendar algorithms: days since 1970-01-01.
fn days_from_civil(year: i32, month: i64, day: i64) -> i64 {
    var y = year as i64;
    if month <= 2 { y -= 1; }
    let era = floor_div(y, 400);
    let yoe = y - era * 400;
    let m = month;
    let doy = (153 * (if m > 2 { m - 3 } else { m + 9 }) + 2) / 5 + day - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return era * 146097 + doe - 719468;
}

fn civil_from_days(z_in: i64) -> Date {
    let z = z_in + 719468;
    let era = floor_div(z, 146097);
    let doe = z - era * 146097;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    var y = yoe + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    if m <= 2 { y += 1; }
    return Date { year: y as! i32, month: m as! u8, day: d as! u8 };
}

fn date(year: i32, month: i64, day: i64) -> Date, bool {
    guard month >= 1 && month <= 12 else { return Date {}, false; }
    let dim = days_in_month(year, month);
    guard day >= 1 && day <= dim else { return Date {}, false; }
    return Date { year: year, month: month as! u8, day: day as! u8 }, true;
}

fn time(hour: i64, minute: i64, second: i64, nanosecond: i64 = 0) -> Time, bool {
    guard hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59
        && second >= 0 && second <= 59 && nanosecond >= 0 && nanosecond < NS_PER_SEC else {
        return Time {}, false;
    }
    return Time {
        hour: hour as! u8,
        minute: minute as! u8,
        second: second as! u8,
        nanosecond: nanosecond as! i32,
    }, true;
}

fn datetime(year: i32, month: i64, day: i64,
            hour: i64 = 0, minute: i64 = 0, second: i64 = 0,
            nanosecond: i64 = 0, offset_sec: i32 = 0) -> DateTime, bool {
    let d, dok = date(year, month, day);
    guard dok else { return DateTime {}, false; }
    let t, tok = time(hour, minute, second, nanosecond);
    guard tok else { return DateTime {}, false; }
    guard offset_sec >= -86399 && offset_sec <= 86399 else { return DateTime {}, false; }
    return DateTime {
        year: d.year, month: d.month, day: d.day,
        hour: t.hour, minute: t.minute, second: t.second,
        nanosecond: t.nanosecond, offset_sec: offset_sec,
    }, true;
}

// 0 = Sunday, 1 = Monday, ..., 6 = Saturday.
fn weekday(d: Date) -> i64 {
    let days = days_from_civil(d.year, d.month, d.day);
    return floor_mod(days + 4, 7);
}

fn weekday(dt: DateTime) -> i64 {
    return weekday(Date { year: dt.year, month: dt.month, day: dt.day });
}

fn day_of_year(d: Date) -> i64 {
    return days_from_civil(d.year, d.month, d.day) - days_from_civil(d.year, 1, 1) + 1;
}

fn day_of_year(dt: DateTime) -> i64 {
    return day_of_year(Date { year: dt.year, month: dt.month, day: dt.day });
}

fn add_days(d: Date, days: i64) -> Date {
    return civil_from_days(days_from_civil(d.year, d.month, d.day) + days);
}

fn add_months(d: Date, months: i64) -> Date {
    let total = (d.year as i64) * 12 + (d.month - 1) + months;
    let ny = floor_div(total, 12) as! i32;
    let nm = floor_mod(total, 12) + 1;
    let dim = days_in_month(ny, nm);
    let nd = if d.day > dim { dim } else { d.day as i64 };
    return Date { year: ny, month: nm as! u8, day: nd as! u8 };
}

fn days_between(a: Date, b: Date) -> i64 {
    return days_from_civil(a.year, a.month, a.day) - days_from_civil(b.year, b.month, b.day);
}

fn cmp(a: Date, b: Date) -> i64 {
    let d = days_between(a, b);
    if d < 0 { return -1; }
    if d > 0 { return 1; }
    return 0;
}

fn before(a: Date, b: Date) -> bool { return cmp(a, b) < 0; }
fn after(a: Date, b: Date) -> bool { return cmp(a, b) > 0; }
fn equal(a: Date, b: Date) -> bool { return cmp(a, b) == 0; }

fn from_unix(secs: i64, nsec: i64 = 0, offset_sec: i32 = 0) -> DateTime {
    let adj_sec = secs + offset_sec + floor_div(nsec, NS_PER_SEC);
    let norm_ns = floor_mod(nsec, NS_PER_SEC);
    let days = floor_div(adj_sec, SEC_PER_DAY);
    let rem = floor_mod(adj_sec, SEC_PER_DAY);
    let d = civil_from_days(days);
    let h = rem / SEC_PER_HOUR;
    let m = (rem % SEC_PER_HOUR) / SEC_PER_MIN;
    let s = rem % SEC_PER_MIN;
    return DateTime {
        year: d.year, month: d.month, day: d.day,
        hour: h as! u8, minute: m as! u8, second: s as! u8,
        nanosecond: norm_ns as! i32, offset_sec: offset_sec,
    };
}

fn from_unix_ms(ms: i64, offset_sec: i32 = 0) -> DateTime {
    let secs = floor_div(ms, 1000);
    let nsec = floor_mod(ms, 1000) * NS_PER_MS;
    return from_unix(secs, nsec, offset_sec);
}

fn from_unix_ns(ns: i64, offset_sec: i32 = 0) -> DateTime {
    let secs = floor_div(ns, NS_PER_SEC);
    let nsec = floor_mod(ns, NS_PER_SEC);
    return from_unix(secs, nsec, offset_sec);
}

fn unix(dt: DateTime) -> i64 {
    let days = days_from_civil(dt.year, dt.month, dt.day);
    let local_sec = days * SEC_PER_DAY
        + dt.hour * SEC_PER_HOUR
        + dt.minute * SEC_PER_MIN
        + dt.second;
    return local_sec - dt.offset_sec;
}

fn unix_ms(dt: DateTime) -> i64 {
    return unix(dt) * 1000 + (dt.nanosecond / NS_PER_MS);
}

fn unix_ns(dt: DateTime) -> i64 {
    return unix(dt) * NS_PER_SEC + dt.nanosecond;
}

fn to_offset(dt: DateTime, offset_sec: i32) -> DateTime {
    return from_unix(unix(dt), dt.nanosecond, offset_sec);
}

fn to_utc(dt: DateTime) -> DateTime {
    return to_offset(dt, 0);
}

fn add(dt: DateTime, d: Duration) -> DateTime {
    let total_ns = dt.nanosecond + d.ns;
    let secs = unix(dt) + floor_div(total_ns, NS_PER_SEC);
    let nsec = floor_mod(total_ns, NS_PER_SEC);
    return from_unix(secs, nsec, dt.offset_sec);
}

fn sub(dt: DateTime, d: Duration) -> DateTime {
    return add(dt, neg(d));
}

fn add_days(dt: DateTime, days: i64) -> DateTime {
    let d = add_days(Date { year: dt.year, month: dt.month, day: dt.day }, days);
    return DateTime {
        year: d.year, month: d.month, day: d.day,
        hour: dt.hour, minute: dt.minute, second: dt.second,
        nanosecond: dt.nanosecond, offset_sec: dt.offset_sec,
    };
}

fn add_months(dt: DateTime, months: i64) -> DateTime {
    let d = add_months(Date { year: dt.year, month: dt.month, day: dt.day }, months);
    return DateTime {
        year: d.year, month: d.month, day: d.day,
        hour: dt.hour, minute: dt.minute, second: dt.second,
        nanosecond: dt.nanosecond, offset_sec: dt.offset_sec,
    };
}

fn start_of_day(dt: DateTime) -> DateTime {
    return DateTime {
        year: dt.year, month: dt.month, day: dt.day,
        hour: 0, minute: 0, second: 0, nanosecond: 0, offset_sec: dt.offset_sec,
    };
}

fn end_of_day(dt: DateTime) -> DateTime {
    return DateTime {
        year: dt.year, month: dt.month, day: dt.day,
        hour: 23, minute: 59, second: 59, nanosecond: 999999999, offset_sec: dt.offset_sec,
    };
}

fn diff(a: DateTime, b: DateTime) -> Duration {
    let ds = unix(a) - unix(b);
    let dn = (a.nanosecond as i64) - b.nanosecond;
    return Duration { ns: ds * NS_PER_SEC + dn };
}

fn cmp(a: DateTime, b: DateTime) -> i64 {
    let ua = unix(a);
    let ub = unix(b);
    if ua < ub { return -1; }
    if ua > ub { return 1; }
    if a.nanosecond < b.nanosecond { return -1; }
    if a.nanosecond > b.nanosecond { return 1; }
    return 0;
}

fn before(a: DateTime, b: DateTime) -> bool { return cmp(a, b) < 0; }
fn after(a: DateTime, b: DateTime) -> bool { return cmp(a, b) > 0; }
fn equal(a: DateTime, b: DateTime) -> bool { return cmp(a, b) == 0; }

fn date_of(dt: DateTime) -> Date {
    return Date { year: dt.year, month: dt.month, day: dt.day };
}

fn time_of(dt: DateTime) -> Time {
    return Time { hour: dt.hour, minute: dt.minute, second: dt.second, nanosecond: dt.nanosecond };
}

fn now_utc() -> DateTime {
    return from_unix_ns(time_ns(), 0);
}

fn now() -> DateTime {
    return now_utc();
}
