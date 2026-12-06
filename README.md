# Toki

Toki (時) is a pure-Goose date, time, duration, formatting, and timezone library for the [Goose](https://github.com/aardappel/goose) programming language, with zero C dependencies.

It provides `Duration`, monotonic `Instant`, `Date`, `Time`, `DateTime`, RFC 3339 / ISO-8601 and RFC 7231 HTTP-date parsing/formatting, `strftime`-style custom formatting, and a pure-Goose TZif (RFC 8536) + POSIX TZ parser for `/usr/share/zoneinfo` and `/etc/localtime`.

## Requirements

- [Goose](https://github.com/aardappel/goose) `v2026.4`

## Quickstart

```goose
import std;
import toki from "..";

fn main() {
    let now = toki::now_local();
    print(toki::to_rfc3339(now));

    let ny, ok = toki::load_zone("America/New_York");
    if ok {
        let in_ny = toki::in_zone(now, ny);
        print("New York:", toki::format_dt(in_ny, "%Y-%m-%d %H:%M:%S %z"));
    }

    let parsed, pok = toki::parse_rfc3339("2026-12-06T13:21:07+05:30");
    if pok {
        print("HTTP-Date:", toki::to_http_date(parsed));
    }
}
```

## Public API

### Duration & Monotonic Instant
- `toki::Duration`: `ns`, `us`, `ms`, `secs`, `mins`, `hours`, `days` (and `duration_*` aliases)
- Conversions & math: `to_ns`, `to_us`, `to_ms`, `to_secs`, `to_secs_f64`, `add`, `sub`, `neg`, `abs`, `mul`, `div`, `cmp`, `is_zero`
- `toki::Instant`: `now_monotonic()`, `elapsed(t)`, `duration_since(later, earlier)`, `add(t, d)`, `sub(t, d)`

### Calendar, Date, Time & DateTime
- `toki::Date`: `date(year, month, day) -> Date, bool`, `is_leap_year(year)`, `days_in_month(year, month)`, `weekday(d)`, `day_of_year(d)`, `add_days(d, days)`, `add_months(d, months)`, `days_between(a, b)`, `cmp(a, b)`, `before(a, b)`, `after(a, b)`, `equal(a, b)`
- `toki::Time`: `time(hour, minute, second, nanosecond = 0) -> Time, bool`
- `toki::DateTime`: `datetime(...) -> DateTime, bool`, `now()`, `now_utc()`, `from_unix(secs, nsec = 0, offset_sec = 0)`, `from_unix_ms(ms, offset_sec = 0)`, `from_unix_ns(ns, offset_sec = 0)`, `unix(dt)`, `unix_ms(dt)`, `unix_ns(dt)`, `to_offset(dt, offset_sec)`, `to_utc(dt)`, `add(dt, duration)`, `sub(dt, duration)`, `add_days(dt, days)`, `add_months(dt, months)`, `start_of_day(dt)`, `end_of_day(dt)`, `diff(a, b)`, `cmp(a, b)`, `before(a, b)`, `after(a, b)`, `equal(a, b)`

### Formatting & Parsing
- `toki::to_rfc3339(dt)` / `toki::parse_rfc3339(s) -> DateTime, bool`
- `toki::to_http_date(dt)` / `toki::parse_http_date(s) -> DateTime, bool` (supports IMF-fixdate, RFC 850, and asctime)
- `toki::to_iso_date(d)` / `toki::parse_date(s) -> Date, bool` and `toki::to_iso_time(t)` / `toki::parse_time(s) -> Time, bool`
- `toki::format_duration(d)` / `toki::parse_duration(s) -> Duration, bool` (e.g. `"1h30m15s"`, `"-250ms"`, `"1.5s"`)
- `toki::format_dt(dt, pattern, tz_name = "")` / `toki::parse_dt(s, pattern) -> DateTime, bool` (`%Y`, `%m`, `%d`, `%H`, `%M`, `%S`, `%f`, `%z`, `%Z`, `%a`, `%A`, `%b`, `%B`, `%j`, `%u`, `%w`, `%%`)

### Timezones (TZif + POSIX TZ)
- `toki::utc()`, `toki::fixed_zone(name, offset_sec)`
- `toki::load_zone(name) -> Zone, bool`, `toki::parse_tzif(bytes, name) -> Zone, bool`, `toki::local_zone() -> Zone`
- `toki::offset_at(zone, unix_sec) -> offset_sec, is_dst, abbr`, `zone.at(year, month, day, hour = 0, minute = 0, second = 0, nanosecond = 0) -> DateTime, bool`
- `toki::in_zone(dt, zone)`, `toki::abbr_in(dt, zone)`, `toki::is_dst_in(dt, zone)`, `toki::format_in(dt, zone, pattern)`, `toki::now_in(zone)`, `toki::now_local()`

## Testing

```sh
goose check test/toki_test.goose
goose build test/toki_test.goose -o test/toki_test && ./test/toki_test
```
