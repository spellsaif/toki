namespace toki;

import std;
import .toki;

fn push_2(out: u8[>..]&, v: i64) {
    out.push(('0' + ((v / 10) % 10)) as! u8);
    out.push(('0' + (v % 10)) as! u8);
}

fn push_4(out: u8[>..]&, v: i64) {
    var val = v;
    if val < 0 {
        out.push('-');
        val = -val;
    }
    out.push(('0' + ((val / 1000) % 10)) as! u8);
    out.push(('0' + ((val / 100) % 10)) as! u8);
    out.push(('0' + ((val / 10) % 10)) as! u8);
    out.push(('0' + (val % 10)) as! u8);
}

fn push_9(out: u8[>..]&, v: i64) {
    var div: i64 = 100000000;
    for _ in 9 {
        out.push(('0' + ((v / div) % 10)) as! u8);
        div /= 10;
    }
}

fn push_offset(out: u8[>..]&, offset_sec: i32, colon: bool = true) {
    var sec = offset_sec as i64;
    if sec < 0 {
        out.push('-');
        sec = -sec;
    } else {
        out.push('+');
    }
    let hh = sec / 3600;
    let mm = (sec % 3600) / 60;
    push_2(out, hh);
    if colon { out.push(':'); }
    push_2(out, mm);
}

fn to_rfc3339(dt: DateTime, out: u8[>..]&) {
    push_4(out, dt.year);
    out.push('-');
    push_2(out, dt.month);
    out.push('-');
    push_2(out, dt.day);
    out.push('T');
    push_2(out, dt.hour);
    out.push(':');
    push_2(out, dt.minute);
    out.push(':');
    push_2(out, dt.second);
    if dt.nanosecond > 0 {
        out.push('.');
        var buf: u8[>..] = [];
        push_9(buf, dt.nanosecond);
        var end = buf.len;
        while end > 0 && buf[end - 1] == '0' { end--; }
        out.append(buf[..end]);
    }
    if dt.offset_sec == 0 {
        out.push('Z');
    } else {
        push_offset(out, dt.offset_sec, true);
    }
}

fn to_rfc3339(dt: DateTime) -> u8[>..] {
    var out: u8[>..] = [];
    to_rfc3339(dt, out);
    return out;
}

fn parse_digits(s: const u8[:], pos: i64, count: i64) -> i64, bool {
    guard pos + count <= s.len else { return 0, false; }
    var val: i64 = 0;
    for i in count {
        let c = s[pos + i];
        guard c >= '0' && c <= '9' else { return 0, false; }
        val = val * 10 + (c - '0');
    }
    return val, true;
}

fn parse_rfc3339(s: const u8[:]) -> DateTime, bool {
    guard s.len >= 20 else { return DateTime {}, false; }
    let year, yok = parse_digits(s, 0, 4);
    guard yok && s[4] == '-' else { return DateTime {}, false; }
    let month, mok = parse_digits(s, 5, 2);
    guard mok && s[7] == '-' else { return DateTime {}, false; }
    let day, dok = parse_digits(s, 8, 2);
    guard dok && (s[10] == 'T' || s[10] == 't' || s[10] == ' ') else { return DateTime {}, false; }
    let hour, hok = parse_digits(s, 11, 2);
    guard hok && s[13] == ':' else { return DateTime {}, false; }
    let minute, miok = parse_digits(s, 14, 2);
    guard miok && s[16] == ':' else { return DateTime {}, false; }
    let second, sok = parse_digits(s, 17, 2);
    guard sok else { return DateTime {}, false; }

    var pos: i64 = 19;
    var nsec: i64 = 0;
    if pos < s.len && s[pos] == '.' {
        pos++;
        let frac_start = pos;
        var mul: i64 = 100000000;
        while pos < s.len && s[pos] >= '0' && s[pos] <= '9' {
            if mul > 0 {
                nsec += (s[pos] - '0') * mul;
                mul /= 10;
            }
            pos++;
        }
        guard pos > frac_start else { return DateTime {}, false; }
    }

    guard pos < s.len else { return DateTime {}, false; }
    var offset_sec: i32 = 0;
    if s[pos] == 'Z' || s[pos] == 'z' {
        pos++;
    } else if s[pos] == '+' || s[pos] == '-' {
        let sign: i64 = if s[pos] == '-' { -1 } else { 1 };
        pos++;
        let oh, ohok = parse_digits(s, pos, 2);
        guard ohok && oh <= 23 else { return DateTime {}, false; }
        pos += 2;
        guard pos < s.len && s[pos] == ':' else { return DateTime {}, false; }
        pos++;
        let om, omok = parse_digits(s, pos, 2);
        guard omok && om <= 59 else { return DateTime {}, false; }
        pos += 2;
        offset_sec = (sign * (oh * 3600 + om * 60)) as! i32;
    } else {
        return DateTime {}, false;
    }

    guard pos == s.len else { return DateTime {}, false; }
    return datetime(year as! i32, month, day, hour, minute, second, nsec, offset_sec);
}

let WD_SHORT: const u8[:][7] = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
let WD_LONG: const u8[:][7] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
let MON_SHORT: const u8[:][12] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
let MON_LONG: const u8[:][12] = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December"
];

fn match_month(s: const u8[:]) -> i64 {
    for i in 12 {
        if s == MON_SHORT[i] { return i + 1; }
    }
    return 0;
}

fn match_weekday(s: const u8[:]) -> i64 {
    for i in 7 {
        if s == WD_SHORT[i] { return i; }
    }
    return -1;
}

fn match_weekday_long(s: const u8[:]) -> i64 {
    for i in 7 {
        if s == WD_LONG[i] { return i; }
    }
    return -1;
}

fn to_http_date(dt: DateTime, out: u8[>..]&) {
    let u = to_utc(dt);
    let wd = weekday(u);
    out.append(WD_SHORT[wd]);
    out.append(", ");
    push_2(out, u.day);
    out.push(' ');
    out.append(MON_SHORT[u.month - 1]);
    out.push(' ');
    push_4(out, u.year);
    out.push(' ');
    push_2(out, u.hour);
    out.push(':');
    push_2(out, u.minute);
    out.push(':');
    push_2(out, u.second);
    out.append(" GMT");
}

fn to_http_date(dt: DateTime) -> u8[>..] {
    var out: u8[>..] = [];
    to_http_date(dt, out);
    return out;
}

// Parses RFC 7231 IMF-fixdate ("Sun, 06 Dec 2026 07:51:07 GMT"),
// RFC 850 ("Sunday, 06-Dec-26 07:51:07 GMT"), and asctime ("Sun Dec  6 07:51:07 2026").
fn parse_http_date(s: const u8[:]) -> DateTime, bool {
    // 1. IMF-fixdate: "Sun, 06 Dec 2026 07:51:07 GMT" (len == 29)
    if s.len == 29 && s[3] == ',' && s[4] == ' ' && s[7] == ' ' && s[11] == ' ' && s[16] == ' ' && s[19] == ':' && s[22] == ':' && s[25..29] == " GMT" {
        guard match_weekday(s[..3]) >= 0 else { return DateTime {}, false; }
        let day, dok = parse_digits(s, 5, 2);
        let mon = match_month(s[8..11]);
        let year, yok = parse_digits(s, 12, 4);
        let hr, hok = parse_digits(s, 17, 2);
        let mn, mok = parse_digits(s, 20, 2);
        let sc, sok = parse_digits(s, 23, 2);
        guard dok && mon > 0 && yok && hok && mok && sok else { return DateTime {}, false; }
        return datetime(year as! i32, mon, day, hr, mn, sc, 0, 0);
    }

    // 2. asctime: "Sun Dec  6 07:51:07 2026" (len == 24)
    if s.len == 24 && s[3] == ' ' && s[7] == ' ' && s[10] == ' ' && s[13] == ':' && s[16] == ':' && s[19] == ' ' {
        guard match_weekday(s[..3]) >= 0 else { return DateTime {}, false; }
        let mon = match_month(s[4..7]);
        var day: i64 = 0;
        var dok = false;
        if s[8] == ' ' {
            day, dok = parse_digits(s, 9, 1);
        } else {
            day, dok = parse_digits(s, 8, 2);
        }
        let hr, hok = parse_digits(s, 11, 2);
        let mn, mok = parse_digits(s, 14, 2);
        let sc, sok = parse_digits(s, 17, 2);
        let year, yok = parse_digits(s, 20, 4);
        guard mon > 0 && dok && hok && mok && sok && yok else { return DateTime {}, false; }
        return datetime(year as! i32, mon, day, hr, mn, sc, 0, 0);
    }

    // 3. RFC 850: "Sunday, 06-Dec-26 07:51:07 GMT"
    let comma = find(s, ", ");
    if comma >= 6 && s.len == comma + 24 && s[comma + 4] == '-' && s[comma + 8] == '-' && s[comma + 11] == ' ' && s[comma + 14] == ':' && s[comma + 17] == ':' && s[comma + 20..] == " GMT" {
        guard match_weekday_long(s[..comma]) >= 0 else { return DateTime {}, false; }
        let day, dok = parse_digits(s, comma + 2, 2);
        let mon = match_month(s[comma + 5..comma + 8]);
        let y2, yok = parse_digits(s, comma + 9, 2);
        let hr, hok = parse_digits(s, comma + 12, 2);
        let mn, mok = parse_digits(s, comma + 15, 2);
        let sc, sok = parse_digits(s, comma + 18, 2);
        guard dok && mon > 0 && yok && hok && mok && sok else { return DateTime {}, false; }
        let year = if y2 >= 70 { 1900 + y2 } else { 2000 + y2 };
        return datetime(year as! i32, mon, day, hr, mn, sc, 0, 0);
    }

    return DateTime {}, false;
}

fn format_dt(dt: DateTime, pattern: const u8[:], out: u8[>..]&, tz_name: const u8[:] = "") {
    var i: i64 = 0;
    while i < pattern.len {
        let c = pattern[i];
        if c != '%' || i + 1 >= pattern.len {
            out.push(c);
            i++;
            continue;
        }
        let spec = pattern[i + 1];
        i += 2;
        if spec == '%' { out.push('%'); }
        else if spec == 'Y' { push_4(out, dt.year); }
        else if spec == 'm' { push_2(out, dt.month); }
        else if spec == 'd' { push_2(out, dt.day); }
        else if spec == 'H' { push_2(out, dt.hour); }
        else if spec == 'M' { push_2(out, dt.minute); }
        else if spec == 'S' { push_2(out, dt.second); }
        else if spec == 'f' { push_9(out, dt.nanosecond); }
        else if spec == 'z' { push_offset(out, dt.offset_sec, false); }
        else if spec == 'Z' {
            if tz_name.len > 0 { out.append(tz_name); }
            else if dt.offset_sec == 0 { out.append("UTC"); }
            else { push_offset(out, dt.offset_sec, true); }
        }
        else if spec == 'a' { out.append(WD_SHORT[weekday(dt)]); }
        else if spec == 'A' { out.append(WD_LONG[weekday(dt)]); }
        else if spec == 'b' { out.append(MON_SHORT[dt.month - 1]); }
        else if spec == 'B' { out.append(MON_LONG[dt.month - 1]); }
        else if spec == 'w' { out.push(('0' + weekday(dt)) as! u8); }
        else if spec == 'u' {
            let w = weekday(dt);
            out.push(('0' + (if w == 0 { 7 } else { w })) as! u8);
        }
        else if spec == 'j' {
            let doy = day_of_year(dt);
            out.push(('0' + ((doy / 100) % 10)) as! u8);
            push_2(out, doy % 100);
        } else {
            out.push('%');
            out.push(spec);
        }
    }
}

fn format_dt(dt: DateTime, pattern: const u8[:], tz_name: const u8[:] = "") -> u8[>..] {
    var out: u8[>..] = [];
    format_dt(dt, pattern, out, tz_name);
    return out;
}

fn parse_dt(s: const u8[:], pattern: const u8[:]) -> DateTime, bool {
    var year: i64 = 1970;
    var month: i64 = 1;
    var day: i64 = 1;
    var hour: i64 = 0;
    var minute: i64 = 0;
    var second: i64 = 0;
    var nsec: i64 = 0;
    var offset_sec: i32 = 0;

    var pi: i64 = 0;
    var si: i64 = 0;
    while pi < pattern.len {
        let c = pattern[pi];
        if c != '%' || pi + 1 >= pattern.len {
            guard si < s.len && s[si] == c else { return DateTime {}, false; }
            pi++;
            si++;
            continue;
        }
        let spec = pattern[pi + 1];
        pi += 2;
        if spec == '%' {
            guard si < s.len && s[si] == '%' else { return DateTime {}, false; }
            si++;
        } else if spec == 'Y' {
            let v, ok = parse_digits(s, si, 4);
            guard ok else { return DateTime {}, false; }
            year = v;
            si += 4;
        } else if spec == 'm' {
            let v, ok = parse_digits(s, si, 2);
            guard ok else { return DateTime {}, false; }
            month = v;
            si += 2;
        } else if spec == 'd' {
            let v, ok = parse_digits(s, si, 2);
            guard ok else { return DateTime {}, false; }
            day = v;
            si += 2;
        } else if spec == 'H' {
            let v, ok = parse_digits(s, si, 2);
            guard ok else { return DateTime {}, false; }
            hour = v;
            si += 2;
        } else if spec == 'M' {
            let v, ok = parse_digits(s, si, 2);
            guard ok else { return DateTime {}, false; }
            minute = v;
            si += 2;
        } else if spec == 'S' {
            let v, ok = parse_digits(s, si, 2);
            guard ok else { return DateTime {}, false; }
            second = v;
            si += 2;
        } else if spec == 'f' {
            let v, ok = parse_digits(s, si, 9);
            guard ok else { return DateTime {}, false; }
            nsec = v;
            si += 9;
        } else if spec == 'b' {
            guard si + 3 <= s.len else { return DateTime {}, false; }
            let m = match_month(s[si..si + 3]);
            guard m > 0 else { return DateTime {}, false; }
            month = m;
            si += 3;
        } else if spec == 'z' {
            guard si < s.len else { return DateTime {}, false; }
            if s[si] == 'Z' {
                offset_sec = 0;
                si++;
            } else if s[si] == '+' || s[si] == '-' {
                let sign: i64 = if s[si] == '-' { -1 } else { 1 };
                si++;
                let oh, ohok = parse_digits(s, si, 2);
                guard ohok && oh <= 23 else { return DateTime {}, false; }
                si += 2;
                if si < s.len && s[si] == ':' { si++; }
                let om, omok = parse_digits(s, si, 2);
                guard omok && om <= 59 else { return DateTime {}, false; }
                si += 2;
                offset_sec = (sign * (oh * 3600 + om * 60)) as! i32;
            } else {
                return DateTime {}, false;
            }
        } else {
            return DateTime {}, false;
        }
    }
    guard si == s.len else { return DateTime {}, false; }
    return datetime(year as! i32, month, day, hour, minute, second, nsec, offset_sec);
}

fn to_iso_date(d: Date, out: u8[>..]&) {
    push_4(out, d.year);
    out.push('-');
    push_2(out, d.month);
    out.push('-');
    push_2(out, d.day);
}

fn to_iso_date(d: Date) -> u8[>..] {
    var out: u8[>..] = [];
    to_iso_date(d, out);
    return out;
}

fn to_iso_date(dt: DateTime) -> u8[>..] {
    return to_iso_date(date_of(dt));
}

fn parse_date(s: const u8[:]) -> Date, bool {
    guard s.len == 10 && s[4] == '-' && s[7] == '-' else { return Date {}, false; }
    let year, yok = parse_digits(s, 0, 4);
    let month, mok = parse_digits(s, 5, 2);
    let day, dok = parse_digits(s, 8, 2);
    guard yok && mok && dok else { return Date {}, false; }
    return date(year as! i32, month, day);
}

fn to_iso_time(t: Time, out: u8[>..]&) {
    push_2(out, t.hour);
    out.push(':');
    push_2(out, t.minute);
    out.push(':');
    push_2(out, t.second);
    if t.nanosecond > 0 {
        out.push('.');
        var buf: u8[>..] = [];
        push_9(buf, t.nanosecond);
        var end = buf.len;
        while end > 0 && buf[end - 1] == '0' { end--; }
        out.append(buf[..end]);
    }
}

fn to_iso_time(t: Time) -> u8[>..] {
    var out: u8[>..] = [];
    to_iso_time(t, out);
    return out;
}

fn to_iso_time(dt: DateTime) -> u8[>..] {
    return to_iso_time(time_of(dt));
}

fn parse_time(s: const u8[:]) -> Time, bool {
    guard s.len >= 8 && s[2] == ':' && s[5] == ':' else { return Time {}, false; }
    let hr, hok = parse_digits(s, 0, 2);
    let mn, mok = parse_digits(s, 3, 2);
    let sc, sok = parse_digits(s, 6, 2);
    guard hok && mok && sok else { return Time {}, false; }
    var pos: i64 = 8;
    var nsec: i64 = 0;
    if pos < s.len && s[pos] == '.' {
        pos++;
        let frac_start = pos;
        var mul: i64 = 100000000;
        while pos < s.len && s[pos] >= '0' && s[pos] <= '9' {
            if mul > 0 {
                nsec += (s[pos] - '0') * mul;
                mul /= 10;
            }
            pos++;
        }
        guard pos > frac_start else { return Time {}, false; }
    }
    guard pos == s.len else { return Time {}, false; }
    return time(hr, mn, sc, nsec);
}

fn format_duration(d: Duration, out: u8[>..]&) {
    if d.ns == 0 {
        out.append("0s");
        return;
    }
    var rem = d.ns;
    if rem < 0 {
        out.push('-');
        rem = -rem;
    }
    let h = rem / NS_PER_HOUR;
    rem = rem % NS_PER_HOUR;
    let m = rem / NS_PER_MIN;
    rem = rem % NS_PER_MIN;
    let sc = rem / NS_PER_SEC;
    let sub_ns = rem % NS_PER_SEC;

    if h > 0 { format(out, h, "h"); }
    if m > 0 { format(out, m, "m"); }
    if sc > 0 {
        if sub_ns == 0 {
            format(out, sc, "s");
        } else {
            format(out, sc, ".");
            var buf: u8[>..] = [];
            push_9(buf, sub_ns);
            var end = buf.len;
            while end > 0 && buf[end - 1] == '0' { end--; }
            out.append(buf[..end]);
            out.push('s');
        }
    } else if h == 0 && m == 0 {
        if sub_ns >= NS_PER_MS {
            let ms_v = sub_ns / NS_PER_MS;
            let rem_ns = sub_ns % NS_PER_MS;
            format(out, ms_v);
            if rem_ns > 0 {
                out.push('.');
                var buf: u8[>..] = [];
                push_9(buf, rem_ns * 1000);
                var end = buf.len;
                while end > 0 && buf[end - 1] == '0' { end--; }
                out.append(buf[..end]);
            }
            out.append("ms");
        } else if sub_ns >= NS_PER_US {
            format(out, sub_ns / NS_PER_US, "us");
        } else {
            format(out, sub_ns, "ns");
        }
    } else if sub_ns > 0 {
        format(out, "0.");
        var buf: u8[>..] = [];
        push_9(buf, sub_ns);
        var end = buf.len;
        while end > 0 && buf[end - 1] == '0' { end--; }
        out.append(buf[..end]);
        out.push('s');
    }
}

fn format_duration(d: Duration) -> u8[>..] {
    var out: u8[>..] = [];
    format_duration(d, out);
    return out;
}

fn parse_duration(s: const u8[:]) -> Duration, bool {
    guard s.len > 0 else { return Duration {}, false; }
    var pos: i64 = 0;
    var sign: i64 = 1;
    if s[pos] == '-' { sign = -1; pos++; }
    else if s[pos] == '+' { pos++; }
    guard pos < s.len else { return Duration {}, false; }

    var total_ns: i64 = 0;
    while pos < s.len {
        let d_start = pos;
        var whole: i64 = 0;
        while pos < s.len && s[pos] >= '0' && s[pos] <= '9' {
            whole = whole * 10 + (s[pos] - '0');
            pos++;
        }
        var frac: f64 = 0.0;
        var has_frac = false;
        if pos < s.len && s[pos] == '.' {
            pos++;
            let f_start = pos;
            var scale: f64 = 0.1;
            while pos < s.len && s[pos] >= '0' && s[pos] <= '9' {
                frac += (s[pos] - '0') * scale;
                scale *= 0.1;
                pos++;
            }
            guard pos > f_start else { return Duration {}, false; }
            has_frac = true;
        }
        guard pos > d_start && pos < s.len else { return Duration {}, false; }

        let u_start = pos;
        while pos < s.len && !(s[pos] >= '0' && s[pos] <= '9') && s[pos] != '.' {
            pos++;
        }
        let unit = s[u_start..pos];
        var unit_ns: i64 = 0;
        if unit == "ns" { unit_ns = 1; }
        else if unit == "us" || unit == "\xC2\xB5s" { unit_ns = NS_PER_US; }
        else if unit == "ms" { unit_ns = NS_PER_MS; }
        else if unit == "s" { unit_ns = NS_PER_SEC; }
        else if unit == "m" { unit_ns = NS_PER_MIN; }
        else if unit == "h" { unit_ns = NS_PER_HOUR; }
        else if unit == "d" { unit_ns = NS_PER_DAY; }
        else { return Duration {}, false; }

        total_ns += whole * unit_ns;
        if has_frac {
            total_ns += ((frac * unit_ns) + 0.5) as! i64;
        }
    }
    return Duration { ns: sign * total_ns }, true;
}
