namespace toki;

import std;
import os;
import .toki;
import .format;

struct TzType {
    utoff: i32 = 0,
    is_dst: bool = false,
    abbr_idx: u8 = 0,
}

struct PosixRule {
    kind: i32 = 0, // 0=none, 1=Jn (1..365 no feb29), 2=n (0..365), 3=Mm.w.d
    m: i32 = 0,
    w: i32 = 0,
    d: i32 = 0,
    sec: i32 = 7200, // default 02:00:00
}

struct PosixTz {
    valid: bool = false,
    std_abbr: u8[..16] = [],
    std_off: i32 = 0, // seconds EAST of UTC (negated from POSIX sign!)
    has_dst: bool = false,
    dst_abbr: u8[..16] = [],
    dst_off: i32 = 0,
    start_rule: PosixRule = PosixRule {},
    end_rule: PosixRule = PosixRule {},
}

struct Zone {
    name: u8[..64] = [],
    fixed_only: bool = true,
    fixed_offset: i32 = 0,
    trans_times: i64[..512] = [],
    trans_types: u8[..512] = [],
    types: TzType[..64] = [],
    abbrs: u8[..256] = [],
    posix: PosixTz = PosixTz {},
}

fn utc() -> Zone {
    var n: u8[..64] = [];
    n.append("UTC");
    return Zone { name: n, fixed_only: true, fixed_offset: 0 };
}

fn fixed_zone(name: const u8[:], offset_sec: i32) -> Zone {
    var n: u8[..64] = [];
    let take = if name.len > 64 { 64 } else { name.len };
    n.append(name[..take]);
    return Zone { name: n, fixed_only: true, fixed_offset: offset_sec };
}

fn read_be_u32(b: const u8[:], pos: i64) -> u32 {
    return ((b[pos] as u32) << 24)
        | ((b[pos + 1] as u32) << 16)
        | ((b[pos + 2] as u32) << 8)
        | b[pos + 3];
}

fn read_be_i32(b: const u8[:], pos: i64) -> i32 {
    return read_be_u32(b, pos) as! i32;
}

fn read_be_i64(b: const u8[:], pos: i64) -> i64 {
    let hi = read_be_u32(b, pos) as u64;
    let lo = read_be_u32(b, pos + 4) as u64;
    return ((hi << 32) | lo) as! i64;
}

fn parse_posix_abbr(s: const u8[:], pos: i64, out: u8[..16]&) -> i64, bool {
    out.clear();
    guard pos < s.len else { return pos, false; }
    var p = pos;
    if s[p] == '<' {
        p++;
        while p < s.len && s[p] != '>' {
            if out.len < 16 { out.push(s[p]); }
            p++;
        }
        guard p < s.len && s[p] == '>' && out.len > 0 else { return pos, false; }
        return p + 1, true;
    }
    while p < s.len {
        let c = s[p];
        let alpha = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
        if !alpha { break; }
        if out.len < 16 { out.push(c); }
        p++;
    }
    guard out.len >= 3 else { return pos, false; }
    return p, true;
}

fn parse_posix_int(s: const u8[:], pos: i64) -> i64, i64, bool {
    var p = pos;
    var val: i64 = 0;
    while p < s.len && s[p] >= '0' && s[p] <= '9' {
        val = val * 10 + (s[p] - '0');
        p++;
    }
    return val, p, p > pos;
}

fn parse_posix_offset(s: const u8[:], pos: i64) -> i32, i64, bool {
    guard pos < s.len else { return 0, pos, false; }
    var p = pos;
    var sign: i64 = 1;
    if s[p] == '+' { p++; }
    else if s[p] == '-' { sign = -1; p++; }
    let hh, p1, hok = parse_posix_int(s, p);
    guard hok else { return 0, pos, false; }
    p = p1;
    var mm: i64 = 0;
    var ss: i64 = 0;
    if p < s.len && s[p] == ':' {
        let m, p2, mok = parse_posix_int(s, p + 1);
        guard mok else { return 0, pos, false; }
        mm = m;
        p = p2;
        if p < s.len && s[p] == ':' {
            let sec, p3, sok = parse_posix_int(s, p + 1);
            guard sok else { return 0, pos, false; }
            ss = sec;
            p = p3;
        }
    }
    // POSIX offsets are west-positive, so negate to get east-positive UTC offset.
    let total = -(sign * (hh * 3600 + mm * 60 + ss));
    return total as! i32, p, true;
}

fn parse_posix_rule(s: const u8[:], pos: i64) -> PosixRule, i64, bool {
    guard pos < s.len else { return PosixRule {}, pos, false; }
    var r = PosixRule {};
    var p = pos;
    if s[p] == 'M' {
        r.kind = 3;
        let m, p1, mok = parse_posix_int(s, p + 1);
        guard mok && p1 < s.len && s[p1] == '.' && m >= 1 && m <= 12 else { return r, pos, false; }
        let w, p2, wok = parse_posix_int(s, p1 + 1);
        guard wok && p2 < s.len && s[p2] == '.' && w >= 1 && w <= 5 else { return r, pos, false; }
        let d, p3, dok = parse_posix_int(s, p2 + 1);
        guard dok && d >= 0 && d <= 6 else { return r, pos, false; }
        r.m = m as! i32;
        r.w = w as! i32;
        r.d = d as! i32;
        p = p3;
    } else if s[p] == 'J' {
        r.kind = 1;
        let d, p1, dok = parse_posix_int(s, p + 1);
        guard dok && d >= 1 && d <= 365 else { return r, pos, false; }
        r.d = d as! i32;
        p = p1;
    } else {
        r.kind = 2;
        let d, p1, dok = parse_posix_int(s, p);
        guard dok && d >= 0 && d <= 365 else { return r, pos, false; }
        r.d = d as! i32;
        p = p1;
    }
    if p < s.len && s[p] == '/' {
        let neg_off, p2, tok = parse_posix_offset(s, p + 1);
        guard tok else { return r, pos, false; }
        r.sec = -neg_off;
        p = p2;
    }
    return r, p, true;
}

fn parse_posix_tz(s: const u8[:]) -> PosixTz {
    var tz = PosixTz {};
    guard s.len > 0 else { return tz; }
    let p1, ok1 = parse_posix_abbr(s, 0, tz.std_abbr);
    guard ok1 else { return tz; }
    let off, p2, ok2 = parse_posix_offset(s, p1);
    guard ok2 else { return tz; }
    tz.std_off = off;
    tz.valid = true;
    if p2 >= s.len { return tz; }

    let p3, ok3 = parse_posix_abbr(s, p2, tz.dst_abbr);
    guard ok3 else { return PosixTz {}; }
    tz.has_dst = true;
    var p = p3;
    if p < s.len && s[p] != ',' {
        let doff, p4, ok4 = parse_posix_offset(s, p);
        guard ok4 else { return PosixTz {}; }
        tz.dst_off = doff;
        p = p4;
    } else {
        tz.dst_off = tz.std_off + 3600;
    }
    if p < s.len && s[p] == ',' {
        let r1, p5, ok5 = parse_posix_rule(s, p + 1);
        guard ok5 && p5 < s.len && s[p5] == ',' else { return PosixTz {}; }
        let r2, p6, ok6 = parse_posix_rule(s, p5 + 1);
        guard ok6 && p6 == s.len else { return PosixTz {}; }
        tz.start_rule = r1;
        tz.end_rule = r2;
    }
    return tz;
}

fn rule_unix_sec(year: i32, r: PosixRule, prior_off: i32) -> i64 {
    var days: i64 = 0;
    if r.kind == 3 {
        let m = r.m as i64;
        let dim = days_in_month(year, m);
        let first_wd = weekday(Date { year: year, month: m as! u8, day: 1 });
        var day = 1 + (r.d - first_wd + 7) % 7 + ((r.w as i64) - 1) * 7;
        while day > dim { day -= 7; }
        days = days_from_civil(year, m, day);
    } else if r.kind == 1 {
        let jan1 = days_from_civil(year, 1, 1);
        var d = (r.d as i64) - 1;
        if is_leap_year(year) && r.d >= 60 { d += 1; }
        days = jan1 + d;
    } else {
        days = days_from_civil(year, 1, 1) + r.d;
    }
    return days * SEC_PER_DAY + r.sec - prior_off;
}

fn eval_posix_tz(pz: const PosixTz&, unix_sec: i64) -> i32, bool, const u8[:] {
    if !pz.has_dst || pz.start_rule.kind == 0 || pz.end_rule.kind == 0 {
        return pz.std_off, false, pz.std_abbr;
    }
    let dt = from_unix(unix_sec, 0, pz.std_off);
    let t_start = rule_unix_sec(dt.year, pz.start_rule, pz.std_off);
    let t_end = rule_unix_sec(dt.year, pz.end_rule, pz.dst_off);
    var in_dst = false;
    if t_start < t_end {
        in_dst = unix_sec >= t_start && unix_sec < t_end;
    } else {
        // Southern hemisphere: DST spans across Jan 1.
        in_dst = unix_sec >= t_start || unix_sec < t_end;
    }
    if in_dst {
        return pz.dst_off, true, pz.dst_abbr;
    }
    return pz.std_off, false, pz.std_abbr;
}

fn parse_tzif(data: const u8[:], name: const u8[:]) -> Zone, bool {
    guard data.len >= 44 && data[..4] == "TZif" else { return Zone {}, false; }
    let ver = data[4];
    var pos: i64 = 0;
    var is_64 = false;

    if ver == '2' || ver == '3' || ver == '4' {
        let ttisut1 = read_be_u32(data, 20) as i64;
        let ttisstd1 = read_be_u32(data, 24) as i64;
        let leap1 = read_be_u32(data, 28) as i64;
        let time1 = read_be_u32(data, 32) as i64;
        let type1 = read_be_u32(data, 36) as i64;
        let char1 = read_be_u32(data, 40) as i64;
        let skip = 44 + time1 * 5 + type1 * 6 + char1 + leap1 * 8 + ttisstd1 + ttisut1;
        guard skip + 44 <= data.len && data[skip..skip + 4] == "TZif" else { return Zone {}, false; }
        pos = skip;
        is_64 = true;
    } else if ver != 0 {
        return Zone {}, false;
    }

    let ttisutcnt = read_be_u32(data, pos + 20) as i64;
    let ttisstdcnt = read_be_u32(data, pos + 24) as i64;
    let leapcnt = read_be_u32(data, pos + 28) as i64;
    let timecnt = read_be_u32(data, pos + 32) as i64;
    let typecnt = read_be_u32(data, pos + 36) as i64;
    let charcnt = read_be_u32(data, pos + 40) as i64;
    guard typecnt > 0 else { return Zone {}, false; }

    var cur = pos + 44;
    let tsize: i64 = if is_64 { 8 } else { 4 };
    let need = timecnt * (tsize + 1) + typecnt * 6 + charcnt + leapcnt * (tsize + 4) + ttisstdcnt + ttisutcnt;
    guard cur + need <= data.len else { return Zone {}, false; }

    var zname: u8[..64] = [];
    let take_name = if name.len > 64 { 64 } else { name.len };
    zname.append(name[..take_name]);
    var z = Zone { name: zname, fixed_only: false };

    let skip_trans = if timecnt > 512 { timecnt - 512 } else { 0 };
    for idx_t in timecnt {
        let t = if is_64 { read_be_i64(data, cur) } else { read_be_i32(data, cur) as i64 };
        if idx_t >= skip_trans { z.trans_times.push(t); }
        cur += tsize;
    }
    for idx_t in timecnt {
        let idx = data[cur];
        guard idx < typecnt else { return Zone {}, false; }
        if idx_t >= skip_trans { z.trans_types.push(idx); }
        cur++;
    }
    for idx_tp in typecnt {
        let utoff = read_be_i32(data, cur);
        let dst = data[cur + 4] != 0;
        let aidx = data[cur + 5];
        if idx_tp < 64 { z.types.push(TzType { utoff: utoff, is_dst: dst, abbr_idx: aidx }); }
        cur += 6;
    }
    let take_abbr = if charcnt > 256 { 256 } else { charcnt };
    z.abbrs.append(data[cur..cur + take_abbr]);
    cur += charcnt + leapcnt * (tsize + 4) + ttisstdcnt + ttisutcnt;

    if is_64 && cur < data.len && data[cur] == '\n' {
        let rest = data[cur + 1..];
        let nl = find(rest, "\n");
        let tz_line = if nl >= 0 { rest[..nl] } else { rest };
        z.posix = parse_posix_tz(tz_line);
    }
    return z, true;
}

fn load_zone(name: const u8[:]) -> Zone, bool {
    if name == "UTC" || name == "Etc/UTC" || name == "GMT" {
        return utc(), true;
    }
    var tzdir: u8[>..] = [];
    var path: u8[>..] = [];
    var raw: u8[>..] = [];
    if env("TZDIR", tzdir) && tzdir.len > 0 {
        format(path, tzdir, "/", name);
        if read_file(path, raw) {
            return parse_tzif(raw, name);
        }
    }
    let bases: const u8[:][3] = ["/usr/share/zoneinfo/", "/usr/lib/zoneinfo/", "/etc/zoneinfo/"];
    for base in bases {
        path.clear();
        raw.clear();
        format(path, base, name);
        if read_file(path, raw) {
            return parse_tzif(raw, name);
        }
    }
    return Zone {}, false;
}

fn local_zone() -> Zone {
    var tz_env: u8[>..] = [];
    if env("TZ", tz_env) && tz_env.len > 0 {
        let spec = if tz_env[0] == ':' { tz_env[1..] } else { tz_env[..] };
        if spec.len > 0 && spec[0] == '/' {
            var raw: u8[>..] = [];
            if read_file(spec, raw) {
                let z, ok = parse_tzif(raw, spec);
                if ok { return z; }
            }
        } else {
            let z, ok = load_zone(spec);
            if ok { return z; }
            let pz = parse_posix_tz(spec);
            if pz.valid {
                var n: u8[..64] = [];
                let take = if spec.len > 64 { 64 } else { spec.len };
                n.append(spec[..take]);
                return Zone { name: n, fixed_only: false, posix: pz };
            }
        }
    }
    var raw_local: u8[>..] = [];
    if read_file("/etc/localtime", raw_local) {
        let z, ok = parse_tzif(raw_local, "Local");
        if ok { return z; }
    }
    return utc();
}

fn abbr_at(z: const Zone&, idx: u8) -> const u8[:] {
    let start = idx as i64;
    guard start < z.abbrs.len else { return ""; }
    var end = start;
    while end < z.abbrs.len && z.abbrs[end] != 0 { end++; }
    return z.abbrs[start..end];
}

fn offset_at(z: const Zone&, unix_sec: i64) -> i32, bool, const u8[:] {
    if z.fixed_only {
        return z.fixed_offset, false, z.name;
    }
    if z.trans_times.len == 0 {
        if z.posix.valid {
            return eval_posix_tz(z.posix, unix_sec);
        }
        if z.types.len > 0 {
            let t0 = z.types[0];
            return t0.utoff, t0.is_dst, abbr_at(z, t0.abbr_idx);
        }
        return z.fixed_offset, false, z.name;
    }

    if unix_sec < z.trans_times[0] {
        // First non-DST type is standard time prior to first transition.
        for tp in z.types {
            if !tp.is_dst {
                return tp.utoff, tp.is_dst, abbr_at(z, tp.abbr_idx);
            }
        }
        let t0 = z.types[0];
        return t0.utoff, t0.is_dst, abbr_at(z, t0.abbr_idx);
    }

    let last = z.trans_times.len - 1;
    if unix_sec >= z.trans_times[last] && z.posix.valid {
        return eval_posix_tz(z.posix, unix_sec);
    }

    // Binary search for largest i with trans_times[i] <= unix_sec.
    var lo: i64 = 0;
    var hi: i64 = last;
    while lo < hi {
        let mid = lo + (hi - lo + 1) / 2;
        if z.trans_times[mid] <= unix_sec {
            lo = mid;
        } else {
            hi = mid - 1;
        }
    }
    let tidx = z.trans_types[lo] as i64;
    let tp = z.types[tidx];
    return tp.utoff, tp.is_dst, abbr_at(z, tp.abbr_idx);
}

fn in_zone(dt: DateTime, z: const Zone&) -> DateTime {
    let u = unix(dt);
    let off, _, _ = offset_at(z, u);
    return from_unix(u, dt.nanosecond, off);
}

fn now_in(z: const Zone&) -> DateTime {
    let ns = time_ns();
    let secs = floor_div(ns, NS_PER_SEC);
    let nsec = floor_mod(ns, NS_PER_SEC);
    let off, _, _ = offset_at(z, secs);
    return from_unix(secs, nsec, off);
}

fn now_local() -> DateTime {
    let z = local_zone();
    return now_in(z);
}

// Resolves a wall-clock date/time in z, returning the DateTime with its UTC offset.
fn at(z: const Zone&, year: i32, month: i64, day: i64,
      hour: i64 = 0, minute: i64 = 0, second: i64 = 0, nanosecond: i64 = 0) -> DateTime, bool {
    let naive, ok = datetime(year, month, day, hour, minute, second, nanosecond, 0);
    guard ok else { return DateTime {}, false; }
    let naive_sec = unix(naive);
    let off1, _, _ = offset_at(z, naive_sec);
    let cand1 = naive_sec - off1;
    let off2, _, _ = offset_at(z, cand1);
    let final_off = if off1 == off2 { off1 } else { off2 };
    return datetime(year, month, day, hour, minute, second, nanosecond, final_off);
}

fn abbr_in(dt: DateTime, z: const Zone&) -> const u8[:] {
    let _, _, abbr = offset_at(z, unix(dt));
    return abbr;
}

fn is_dst_in(dt: DateTime, z: const Zone&) -> bool {
    let _, dst, _ = offset_at(z, unix(dt));
    return dst;
}

fn format_in(dt: DateTime, z: const Zone&, pattern: const u8[:]) -> u8[>..] {
    let u = unix(dt);
    let off, _, abbr = offset_at(z, u);
    let local_dt = from_unix(u, dt.nanosecond, off);
    return format_dt(local_dt, pattern, abbr);
}
