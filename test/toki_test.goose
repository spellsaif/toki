import std;
import os;
import toki from "..";

fn test_duration_and_instant() {
    let d1 = toki::duration_secs(2);
    let d2 = toki::duration_ms(500);
    let sum = toki::add(d1, d2);
    assert(toki::to_ms(sum) == 2500);
    assert(toki::to_ns(sum) == 2500000000);
    assert(toki::to_secs(toki::sub(d1, d2)) == 1);
    assert(toki::to_ms(toki::neg(d2)) == -500);
    assert(toki::to_ms(toki::abs(toki::neg(d2))) == 500);
    assert(toki::to_secs(toki::mul(d1, 3)) == 6);
    assert(toki::to_secs(toki::div(d1, 2)) == 1);
    assert(toki::cmp(d1, d2) == 1 && toki::cmp(d2, d1) == -1 && toki::cmp(d1, d1) == 0);
    assert(toki::is_zero(toki::duration_ns(0)));

    let t0 = toki::now_monotonic();
    let t1 = toki::add(t0, toki::duration_ms(10));
    assert(toki::to_ms(toki::duration_since(t1, t0)) == 10);
    assert(toki::to_ns(toki::elapsed(t0)) >= 0);
}

fn test_calendar_and_datetime() {
    // Leap year rules (1900 false, 2000 true, 2024 true, 2025 false).
    assert(!toki::is_leap_year(1900));
    assert(toki::is_leap_year(2000));
    assert(toki::is_leap_year(2024));
    assert(!toki::is_leap_year(2025));
    assert(toki::days_in_month(2024, 2) == 29);
    assert(toki::days_in_month(2025, 2) == 28);

    // Validation.
    let _, bad_feb = toki::date(2025, 2, 29);
    assert(!bad_feb);
    let d_leap, ok_leap = toki::date(2024, 2, 29);
    assert(ok_leap && toki::day_of_year(d_leap) == 60);

    let _, bad_hr = toki::datetime(2026, 12, 6, 24, 0, 0);
    assert(!bad_hr);

    // Epoch and pre-epoch round-trips.
    let ep = toki::from_unix(0);
    assert(ep.year == 1970 && ep.month == 1 && ep.day == 1 && ep.hour == 0 && toki::weekday(ep) == 4);
    assert(toki::unix(ep) == 0);

    let pre = toki::from_unix(-86400);
    assert(pre.year == 1969 && pre.month == 12 && pre.day == 31 && pre.hour == 0 && toki::weekday(pre) == 3);
    assert(toki::unix(pre) == -86400);

    let sub = toki::from_unix_ms(-500);
    assert(sub.year == 1969 && sub.month == 12 && sub.day == 31 && sub.hour == 23 && sub.minute == 59 && sub.second == 59 && sub.nanosecond == 500000000);

    // Date arithmetic & month-end clamping.
    let jan31, _ = toki::date(2025, 1, 31);
    let feb28 = toki::add_months(jan31, 1);
    assert(feb28.year == 2025 && feb28.month == 2 && feb28.day == 28);
    let dec31 = toki::add_days(jan31, -31);
    assert(dec31.year == 2024 && dec31.month == 12 && dec31.day == 31);

    // DateTime add, diff, offset, cmp.
    let dt1, ok1 = toki::datetime(2026, 12, 6, 13, 21, 7, 123000000, 19800); // +05:30
    assert(ok1);
    let dt_utc = toki::to_utc(dt1);
    assert(dt_utc.hour == 7 && dt_utc.minute == 51 && dt_utc.second == 7 && dt_utc.offset_sec == 0);
    assert(toki::cmp(dt1, dt_utc) == 0);

    let dt2 = toki::add(dt1, toki::duration_hours(2));
    assert(dt2.hour == 15 && dt2.offset_sec == 19800);
    assert(toki::to_secs(toki::diff(dt2, dt1)) == 7200);
}

fn test_rfc3339_and_http_date() {
    let dt, ok = toki::parse_rfc3339("2026-12-06T13:21:07.123456000+05:30");
    assert(ok);
    assert(dt.year == 2026 && dt.month == 12 && dt.day == 6);
    assert(dt.hour == 13 && dt.minute == 21 && dt.second == 7 && dt.nanosecond == 123456000 && dt.offset_sec == 19800);
    assert(toki::to_rfc3339(dt) == "2026-12-06T13:21:07.123456+05:30");

    let zdt, zok = toki::parse_rfc3339("2026-12-06T07:51:07Z");
    assert(zok && toki::cmp(dt, zdt) != 0);
    let zdt_no_ns, _ = toki::datetime(2026, 12, 6, 13, 21, 7, 0, 19800);
    assert(toki::cmp(zdt, zdt_no_ns) == 0);
    assert(toki::to_rfc3339(zdt) == "2026-12-06T07:51:07Z");

    let _, bad_r1 = toki::parse_rfc3339("2026-13-01T00:00:00Z");
    assert(!bad_r1);
    let _, bad_r2 = toki::parse_rfc3339("2026-12-06T07:51:07Zextra");
    assert(!bad_r2);
    let _, bad_r3 = toki::parse_rfc3339("2026-12-06T07:51:07.");
    assert(!bad_r3);

    // HTTP-date: IMF-fixdate, RFC 850, asctime.
    let h1, hok1 = toki::parse_http_date("Sun, 06 Dec 2026 07:51:07 GMT");
    assert(hok1 && toki::unix(h1) == toki::unix(zdt));
    assert(toki::to_http_date(dt) == "Sun, 06 Dec 2026 07:51:07 GMT");

    let h2, hok2 = toki::parse_http_date("Sunday, 06-Dec-26 07:51:07 GMT");
    assert(hok2 && toki::unix(h2) == toki::unix(zdt));

    let h3, hok3 = toki::parse_http_date("Sun Dec  6 07:51:07 2026");
    assert(hok3 && toki::unix(h3) == toki::unix(zdt));

    // Custom format_dt / parse_dt.
    let formatted = toki::format_dt(dt, "%Y/%m/%d %H:%M:%S %a %b %z %Z", "IST");
    assert(formatted == "2026/12/06 13:21:07 Sun Dec +0530 IST");

    let parsed, pok = toki::parse_dt("2026-Dec-06 13:21:07 +05:30", "%Y-%b-%d %H:%M:%S %z");
    assert(pok && parsed.year == 2026 && parsed.month == 12 && parsed.day == 6 && parsed.offset_sec == 19800);
}

fn push_be_u32(out: u8[>..]&, v: u32) {
    out.push(((v >> 24) & 255) as! u8);
    out.push(((v >> 16) & 255) as! u8);
    out.push(((v >> 8) & 255) as! u8);
    out.push((v & 255) as! u8);
}

fn push_be_i64(out: u8[>..]&, v: i64) {
    let u = v as! u64;
    push_be_u32(out, (u >> 32) as! u32);
    push_be_u32(out, (u & 0xFFFFFFFF) as! u32);
}

fn test_timezones_and_tzif() {
    let u = toki::utc();
    let ist = toki::fixed_zone("IST", 5 * 3600 + 1800);
    let now_u = toki::now_utc();
    let now_i = toki::in_zone(now_u, ist);
    assert(now_i.offset_sec == 19800 && toki::unix(now_i) == toki::unix(now_u));

    // Synthetic TZif v2 binary: 1 transition at 1700000000 -> +02:00 DST "XDT", prior -01:00 "XST", footer "XST1XDT,M3.2.0,M11.1.0".
    var tzif: u8[>..] = [];
    // v1 header (44 bytes): 0 transitions, 1 type, 4 chars ("XST\0")
    tzif.append("TZif2");
    for _ in 15 { tzif.push(0); }
    push_be_u32(tzif, 0);
    push_be_u32(tzif, 0);
    push_be_u32(tzif, 0);
    push_be_u32(tzif, 0);
    push_be_u32(tzif, 1);
    push_be_u32(tzif, 4);
    // v1 data: 1 ttinfo (6 bytes) + 4 chars
    push_be_u32(tzif, 0);
    tzif.push(0);
    tzif.push(0);
    tzif.append("XST");
    tzif.push(0);

    // v2 header (44 bytes): 1 transition, 2 types, 8 chars ("XST\0XDT\0")
    tzif.append("TZif2");
    for _ in 15 { tzif.push(0); }
    push_be_u32(tzif, 0);
    push_be_u32(tzif, 0);
    push_be_u32(tzif, 0);
    push_be_u32(tzif, 1);
    push_be_u32(tzif, 2);
    push_be_u32(tzif, 8);
    // v2 data: 1x i64 transition, 1x u8 type_idx, 2x ttinfo, 8 chars, footer
    push_be_i64(tzif, 1700000000);
    tzif.push(1);
    // type 0: -3600, std, abbr 0 ("XST")
    push_be_u32(tzif, (-3600 as i32) as! u32);
    tzif.push(0);
    tzif.push(0);
    // type 1: +7200, dst, abbr 4 ("XDT")
    push_be_u32(tzif, 7200);
    tzif.push(1);
    tzif.push(4);
    tzif.append("XST");
    tzif.push(0);
    tzif.append("XDT");
    tzif.push(0);
    tzif.append("\nXST1XDT,M3.2.0,M11.1.0\n");

    let syn, sok = toki::parse_tzif(tzif, "Test/Zone");
    assert(sok);
    let o_before, d_before, a_before = toki::offset_at(syn, 1699999999);
    assert(o_before == -3600 && !d_before && a_before == "XST");
    let o_at, d_at, a_at = toki::offset_at(syn, 1700000000);
    // At >= last transition, POSIX footer applies (1700000000 is Nov 14 2023, after M11.1.0 -> std XST -3600)
    assert(o_at == -3600 && !d_at && a_at == "XST");
    // In July 2026 (DST active under M3.2.0..M11.1.0) -> +00:00 (XST1XDT => std=-1h, dst=0h)
    let jul, _ = toki::datetime(2026, 7, 1, 12, 0, 0);
    let o_jul, d_jul, a_jul = toki::offset_at(syn, toki::unix(jul));
    assert(o_jul == 0 && d_jul && a_jul == "XDT");

    // System zoneinfo if present on host.
    let kolkata, kok = toki::load_zone("Asia/Kolkata");
    if kok {
        let ko, kdst, _ = toki::offset_at(kolkata, toki::unix(jul));
        assert(ko == 19800 && !kdst);
    }
    let ny, nok = toki::load_zone("America/New_York");
    if nok {
        let jan, _ = toki::datetime(2026, 1, 15, 12, 0, 0);
        let o_jan, dst_jan, abbr_jan = toki::offset_at(ny, toki::unix(jan));
        assert(o_jan == -18000 && !dst_jan && abbr_jan == "EST");

        let o_ny_jul, dst_ny_jul, abbr_ny_jul = toki::offset_at(ny, toki::unix(jul));
        assert(o_ny_jul == -14400 && dst_ny_jul && abbr_ny_jul == "EDT");
    }

    let loc = toki::local_zone();
    let nl = toki::now_local();
    assert(nl.year >= 2026 && loc.name.len > 0);
    let _ = toki::now_in(u);
    let _ = toki::now();

    // Short duration constructors, sub, before/after/equal, DateTime calendar helpers.
    let d_short = toki::add(toki::hours(1), toki::mins(30));
    assert(toki::format_duration(d_short) == "1h30m");
    assert(toki::format_duration(toki::ms(250)) == "250ms");
    assert(toki::format_duration(toki::secs(0)) == "0s");
    assert(toki::format_duration(toki::neg(toki::ms(500))) == "-500ms");

    let pd, pok = toki::parse_duration("1h30m15s");
    assert(pok && toki::to_secs(pd) == 5415);
    let pd2, pok2 = toki::parse_duration("-250ms");
    assert(pok2 && toki::to_ms(pd2) == -250);
    let pd3, pok3 = toki::parse_duration("1.5s");
    assert(pok3 && toki::to_ms(pd3) == 1500);
    let _, bad_pd = toki::parse_duration("10x");
    assert(!bad_pd);

    let dt_a, _ = toki::datetime(2026, 12, 6, 10, 0, 0);
    let dt_b = dt_a.add(toki::hours(2));
    assert(dt_a.before(dt_b) && dt_b.after(dt_a) && dt_a.equal(dt_a));
    assert(dt_b.sub(toki::hours(2)).equal(dt_a));
    assert(dt_a.start_of_day().hour == 0 && dt_a.end_of_day().hour == 23 && dt_a.end_of_day().nanosecond == 999999999);
    assert(dt_a.add_days(1).day == 7 && dt_a.add_months(1).month == 1 && dt_a.add_months(1).year == 2027);

    // Date comparison & ISO date/time parse/format.
    let da, _ = toki::parse_date("2026-12-06");
    let db, _ = toki::parse_date("2026-12-10");
    assert(da.before(db) && db.days_between(da) == 4);
    assert(toki::to_iso_date(da) == "2026-12-06");
    let ta, tok_ta = toki::parse_time("13:21:07.500");
    assert(tok_ta && toki::to_iso_time(ta) == "13:21:07.5");

    // Zone.at + format_in.
    if nok {
        let ny_win, w_ok = ny.at(2026, 1, 15, 9, 30, 0);
        assert(w_ok && ny_win.offset_sec == -18000 && ny_win.abbr_in(ny) == "EST" && !ny_win.is_dst_in(ny));
        let ny_sum, s_ok = ny.at(2026, 7, 15, 9, 30, 0);
        assert(s_ok && ny_sum.offset_sec == -14400 && ny_sum.abbr_in(ny) == "EDT" && ny_sum.is_dst_in(ny));
        assert(ny_sum.format_in(ny, "%Y-%m-%d %H:%M %Z") == "2026-07-15 09:30 EDT");
    }
}

fn test_edge_cases() {
    // 1. Pre-epoch negative nanosecond boundary.
    let pre1 = toki::from_unix_ns(-1);
    assert(pre1.year == 1969 && pre1.month == 12 && pre1.day == 31 && pre1.hour == 23 && pre1.minute == 59 && pre1.second == 59 && pre1.nanosecond == 999999999);
    assert(toki::unix_ns(pre1) == -1);

    // 2. Sub-second borrow/carry in add/sub.
    let base, _ = toki::datetime(2026, 1, 1, 0, 0, 0, 200000000, 0);
    let sub1 = base.sub(toki::ms(500));
    assert(sub1.year == 2025 && sub1.month == 12 && sub1.day == 31 && sub1.hour == 23 && sub1.minute == 59 && sub1.second == 59 && sub1.nanosecond == 700000000);
    assert(sub1.add(toki::ms(500)).equal(base));

    // 3. Leap-year & century month clamping.
    let feb29, _ = toki::date(2024, 2, 29);
    let next_yr = toki::add_months(feb29, 12);
    assert(next_yr.year == 2025 && next_yr.month == 2 && next_yr.day == 28);
    let mar31, _ = toki::date(2024, 3, 31);
    let back_feb = toki::add_months(mar31, -1);
    assert(back_feb.year == 2024 && back_feb.month == 2 && back_feb.day == 29);
    assert(!toki::is_leap_year(2100));

    // 4. Invalid inputs rejected cleanly.
    let _, b1 = toki::parse_http_date("Funday, 06-Dec-26 07:51:07 GMT");
    assert(!b1);
    let _, b2 = toki::parse_date("2025-02-29");
    assert(!b2);
    let _, b3 = toki::parse_time("23:60:00");
    assert(!b3);
    let _, b4 = toki::parse_duration("");
    assert(!b4);
    let _, b5 = toki::parse_duration("1.5");
    assert(!b5);
    let _, b6 = toki::parse_tzif("not-tzif", "bad");
    assert(!b6);

    // 5. Duration format/parse round-trips across all units.
    assert(toki::format_duration(toki::ns(42)) == "42ns");
    assert(toki::format_duration(toki::us(7)) == "7us");
    assert(toki::format_duration(toki::ns(1500000)) == "1.5ms");
    let d_us, ok_us = toki::parse_duration("250us");
    assert(ok_us && toki::to_us(d_us) == 250);
    let d_d, ok_d = toki::parse_duration("2d");
    assert(ok_d && toki::to_secs(d_d) == 2 * 86400);

    // 6. Exact DST transition seconds & future year (POSIX TZ tail) for America/New_York.
    let ny, nok = toki::load_zone("America/New_York");
    if nok {
        // Spring forward: 2026-03-08 07:00:00Z
        let before_sf, _ = toki::datetime(2026, 3, 8, 6, 59, 59);
        let at_sf, _ = toki::datetime(2026, 3, 8, 7, 0, 0);
        assert(!before_sf.is_dst_in(ny) && before_sf.abbr_in(ny) == "EST");
        assert(at_sf.is_dst_in(ny) && at_sf.abbr_in(ny) == "EDT");

        // Fall back: 2026-11-01 06:00:00Z
        let before_fb, _ = toki::datetime(2026, 11, 1, 5, 59, 59);
        let at_fb, _ = toki::datetime(2026, 11, 1, 6, 0, 0);
        assert(before_fb.is_dst_in(ny) && before_fb.abbr_in(ny) == "EDT");
        assert(!at_fb.is_dst_in(ny) && at_fb.abbr_in(ny) == "EST");

        // Future year 2045 (beyond TZif transition table, uses POSIX TZ footer).
        let jul_2045, _ = toki::datetime(2045, 7, 1, 12, 0, 0);
        let jan_2045, _ = toki::datetime(2045, 1, 15, 12, 0, 0);
        assert(jul_2045.is_dst_in(ny) && jul_2045.abbr_in(ny) == "EDT");
        assert(!jan_2045.is_dst_in(ny) && jan_2045.abbr_in(ny) == "EST");
    }

    // 7. Southern hemisphere POSIX TZ (DST spans across Jan 1).
    let syd_pz = toki::parse_posix_tz("AEST-10AEDT,M10.1.0,M4.1.0/3");
    assert(syd_pz.valid);
    let jan_syd, _ = toki::datetime(2026, 1, 15, 0, 0, 0);
    let jul_syd, _ = toki::datetime(2026, 7, 15, 0, 0, 0);
    let off_j, dst_j, abbr_j = toki::eval_posix_tz(syd_pz, toki::unix(jan_syd));
    let off_jl, dst_jl, abbr_jl = toki::eval_posix_tz(syd_pz, toki::unix(jul_syd));
    assert(dst_j && off_j == 39600 && abbr_j == "AEDT");
    assert(!dst_jl && off_jl == 36000 && abbr_jl == "AEST");
}

fn main() {
    test_duration_and_instant();
    test_calendar_and_datetime();
    test_rfc3339_and_http_date();
    test_timezones_and_tzif();
    test_edge_cases();
    print("toki_test: ok");
}
