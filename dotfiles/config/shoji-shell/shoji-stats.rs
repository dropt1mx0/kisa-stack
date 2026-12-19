use std::collections::HashMap;
use std::ffi::CString;
use std::fs;
use std::io::{self, BufRead, Write};
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread;
use std::time::{Duration, Instant};

#[repr(C)]
#[derive(Default)]
struct Statvfs {
    f_bsize: u64,
    f_frsize: u64,
    f_blocks: u64,
    f_bfree: u64,
    f_bavail: u64,
    f_files: u64,
    f_ffree: u64,
    f_favail: u64,
    f_fsid: u64,
    f_flag: u64,
    f_namemax: u64,
    __f_spare: [i32; 6],
}

extern "C" {
    fn statvfs(path: *const i8, buf: *mut Statvfs) -> i32;
    fn sysconf(name: i32) -> i64;
}

fn json_escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for ch in s.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn disk_json(label: &str, path: &str) -> String {
    let c_path = match CString::new(path) {
        Ok(p) => p,
        Err(_) => return format!(r#"{{"label":{},"path":{},"mounted":false,"used":0,"total":0}}"#, json_escape(label), json_escape(path)),
    };
    let mut buf = Statvfs::default();
    let rc = unsafe { statvfs(c_path.as_ptr(), &mut buf) };
    if rc != 0 || buf.f_blocks == 0 {
        return format!(r#"{{"label":{},"path":{},"mounted":false,"used":0,"total":0}}"#, json_escape(label), json_escape(path));
    }
    let frsize = if buf.f_frsize > 0 { buf.f_frsize } else { buf.f_bsize };
    let total = buf.f_blocks.saturating_mul(frsize);
    let free = buf.f_bfree.saturating_mul(frsize);
    let used = total.saturating_sub(free);
    format!(
        r#"{{"label":{},"path":{},"mounted":true,"used":{},"total":{}}}"#,
        json_escape(label),
        json_escape(path),
        used,
        total
    )
}

fn cpu_sample() -> (u64, u64) {
    if let Ok(text) = fs::read_to_string("/proc/stat") {
        if let Some(first) = text.lines().next() {
            let nums: Vec<u64> = first
                .split_whitespace()
                .skip(1)
                .take(8)
                .filter_map(|v| v.parse::<u64>().ok())
                .collect();
            if nums.len() >= 5 {
                let total: u64 = nums.iter().sum();
                let idle = nums[3] + nums[4];
                return (total, idle);
            }
        }
    }
    (0, 0)
}

fn cpu_temperature() -> Option<f64> {
    let hwmon_dir = Path::new("/sys/class/hwmon");
    let entries = fs::read_dir(hwmon_dir).ok()?;
    for entry in entries.flatten() {
        let dir = entry.path();
        let name = fs::read_to_string(dir.join("name")).unwrap_or_default();
        let name = name.trim();
        if matches!(name, "coretemp" | "k10temp" | "zenpower" | "acpitz") {
            if let Ok(files) = fs::read_dir(&dir) {
                for f in files.flatten() {
                    let fname = f.file_name().to_string_lossy().into_owned();
                    if fname.starts_with("temp") && fname.ends_with("_input") {
                        if let Ok(val) = fs::read_to_string(f.path()) {
                            if let Ok(mc) = val.trim().parse::<f64>() {
                                return Some((mc / 100.0).round() / 10.0);
                            }
                        }
                    }
                }
            }
        }
    }
    None
}

struct IntelGpu {
    gt_dir: Option<std::path::PathBuf>,
    prev_time: Option<Instant>,
    prev_idle_ms: Option<u64>,
}

impl IntelGpu {
    fn new() -> Self {
        let mut gt_dir = None;
        if let Ok(cards) = fs::read_dir("/sys/class/drm") {
            let mut card_paths: Vec<_> = cards.flatten().map(|e| e.path()).collect();
            card_paths.sort();
            'outer: for card in card_paths {
                let gt_root = card.join("gt");
                if let Ok(gts) = fs::read_dir(gt_root) {
                    let mut gt_paths: Vec<_> = gts.flatten().map(|e| e.path()).collect();
                    gt_paths.sort();
                    for gt in gt_paths {
                        if gt.join("rc6_residency_ms").is_file() {
                            let enabled = fs::read_to_string(gt.join("rc6_enable"))
                                .map(|s| s.trim() != "0")
                                .unwrap_or(true);
                            if enabled {
                                gt_dir = Some(gt);
                                break 'outer;
                            }
                        }
                    }
                }
            }
        }
        let mut s = Self {
            gt_dir,
            prev_time: None,
            prev_idle_ms: None,
        };
        if let Some(idle) = s.read_idle_ms() {
            s.prev_time = Some(Instant::now());
            s.prev_idle_ms = Some(idle);
        }
        s
    }

    fn read_idle_ms(&self) -> Option<u64> {
        let dir = self.gt_dir.as_ref()?;
        let mut total = 0u64;
        let mut found = false;
        for name in ["rc6_residency_ms", "rc6p_residency_ms", "rc6pp_residency_ms"] {
            if let Ok(s) = fs::read_to_string(dir.join(name)) {
                if let Ok(v) = s.trim().parse::<u64>() {
                    total += v;
                    found = true;
                }
            }
        }
        if found { Some(total) } else { None }
    }

    fn read_freq_mhz(&self) -> Option<u64> {
        if let Some(dir) = self.gt_dir.as_ref() {
            for name in ["rps_act_freq_mhz", "rps_cur_freq_mhz"] {
                if let Ok(s) = fs::read_to_string(dir.join(name)) {
                    if let Ok(v) = s.trim().parse::<u64>() {
                        return Some(v);
                    }
                }
            }
        }
        if let Ok(entries) = fs::read_dir("/sys/class/drm") {
            for entry in entries.flatten() {
                if let Ok(s) = fs::read_to_string(entry.path().join("gt_cur_freq_mhz")) {
                    if let Ok(v) = s.trim().parse::<u64>() {
                        return Some(v);
                    }
                }
            }
        }
        None
    }

    fn sample_json(&mut self) -> String {
        let now = Instant::now();
        let idle = self.read_idle_ms();
        let freq = self.read_freq_mhz();
        let load = match (self.prev_time, self.prev_idle_ms, idle) {
            (Some(pt), Some(pi), Some(ci)) => {
                let dt_ms = now.duration_since(pt).as_secs_f64() * 1000.0;
                if dt_ms > 1.0 && ci >= pi {
                    let idle_pct = ((ci - pi) as f64) * 100.0 / dt_ms;
                    Some((100.0 - idle_pct).clamp(0.0, 100.0).round() as u64)
                } else {
                    None
                }
            }
            _ => None,
        };
        if let Some(ci) = idle {
            self.prev_time = Some(now);
            self.prev_idle_ms = Some(ci);
        }
        if load.is_none() && freq.is_none() {
            return "null".to_string();
        }
        let load_str = load.map(|v| v.to_string()).unwrap_or_else(|| "null".to_string());
        let freq_str = freq.map(|v| v.to_string()).unwrap_or_else(|| "null".to_string());
        format!(
            r#"{{"load":{},"temperature":null,"used":null,"total":null,"freqMhz":{}}}"#,
            load_str, freq_str
        )
    }
}

fn meminfo() -> (u64, u64) {
    let mut total = 0u64;
    let mut avail = 0u64;
    if let Ok(text) = fs::read_to_string("/proc/meminfo") {
        for line in text.lines() {
            if let Some(rest) = line.strip_prefix("MemTotal:") {
                total = rest.split_whitespace().next().and_then(|v| v.parse::<u64>().ok()).unwrap_or(0) * 1024;
            } else if let Some(rest) = line.strip_prefix("MemAvailable:") {
                avail = rest.split_whitespace().next().and_then(|v| v.parse::<u64>().ok()).unwrap_or(0) * 1024;
            }
        }
    }
    (total.saturating_sub(avail), total)
}

fn uptime_secs() -> u64 {
    fs::read_to_string("/proc/uptime")
        .ok()
        .and_then(|s| s.split_whitespace().next()?.parse::<f64>().ok())
        .map(|v| v as u64)
        .unwrap_or(0)
}

struct ProcEntry {
    pid: u32,
    ppid: u32,
    name: String,
    cpu_ticks: u64,
    start_time: u64,
    rss_bytes: u64,
}

fn map_app_name(name: &str) -> (&'static str, &'static str, &'static str) {
    let lower = name.to_lowercase();
    if lower.contains("antigravity") || lower == "language_server" {
        return ("antigravity", "Antigravity", "applications");
    }
    if lower.contains("telegram") {
        return ("telegram", "Telegram", "applications");
    }
    if lower.contains("youtube-music") {
        return ("youtube music", "YouTube Music", "applications");
    }
    if lower.contains("chrome") || lower.contains("chromium") {
        return ("chrome", "Chrome", "applications");
    }
    if lower == "quickshell" {
        return ("quickshell", "Quickshell", "applications");
    }
    if lower == "shoji_wm" {
        return ("shoji_wm", "ShojiWM", "applications");
    }
    if lower == "foot" {
        return ("foot", "Foot", "applications");
    }
    if lower == "dolphin" {
        return ("dolphin", "Dolphin", "applications");
    }
    if lower.contains("codex") {
        return ("codex", "Codex", "applications");
    }
    if lower.contains("claude") {
        return ("claude", "Claude", "applications");
    }
    if lower.contains("opencode") {
        return ("opencode", "OpenCode", "applications");
    }
    if lower == "blender" {
        return ("blender", "Blender", "applications");
    }
    ("", "", "applications")
}

struct ProcSampler {
    prev_ticks: HashMap<(u32, u64), u64>,
    prev_total: u64,
    scores: HashMap<String, f64>,
    page_size: u64,
}

impl ProcSampler {
    fn new() -> Self {
        let ps = unsafe { sysconf(30) }; // _SC_PAGESIZE = 30 on Linux
        Self {
            prev_ticks: HashMap::new(),
            prev_total: 0,
            scores: HashMap::new(),
            page_size: if ps > 0 { ps as u64 } else { 4096 },
        }
    }

    fn sample(&mut self, total_cpu: u64, mem_total: u64) -> String {
        let mut records: HashMap<u32, ProcEntry> = HashMap::new();
        if let Ok(entries) = fs::read_dir("/proc") {
            for entry in entries.flatten() {
                let fname = entry.file_name();
                let pid: u32 = match fname.to_string_lossy().parse() {
                    Ok(p) => p,
                    Err(_) => continue,
                };
                let pdir = entry.path();
                let stat = match fs::read_to_string(pdir.join("stat")) {
                    Ok(s) => s,
                    Err(_) => continue,
                };
                let open_paren = match stat.find('(') {
                    Some(i) => i,
                    None => continue,
                };
                let close_paren = match stat.rfind(')') {
                    Some(i) => i,
                    None => continue,
                };
                let comm = stat[open_paren + 1..close_paren].to_string();
                let rest: Vec<&str> = stat[close_paren + 2..].split_whitespace().collect();
                if rest.len() < 20 {
                    continue;
                }
                let ppid: u32 = rest[1].parse().unwrap_or(0);
                let utime: u64 = rest[11].parse().unwrap_or(0);
                let stime: u64 = rest[12].parse().unwrap_or(0);
                let start_time: u64 = rest[19].parse().unwrap_or(0);
                let rss_pages: u64 = fs::read_to_string(pdir.join("statm"))
                    .ok()
                    .and_then(|m| m.split_whitespace().nth(1)?.parse::<u64>().ok())
                    .unwrap_or(0);
                records.insert(
                    pid,
                    ProcEntry {
                        pid,
                        ppid,
                        name: comm,
                        cpu_ticks: utime + stime,
                        start_time,
                        rss_bytes: rss_pages * self.page_size,
                    },
                );
            }
        }

        let elapsed = total_cpu.saturating_sub(self.prev_total);
        let mut next_ticks = HashMap::with_capacity(records.len());

        struct Group {
            key: String,
            name: String,
            icon: String,
            cpu: f64,
            rss: u64,
            count: u32,
            score: f64,
        }
        let mut groups: HashMap<String, Group> = HashMap::new();

        for info in records.values() {
            let ident = (info.pid, info.start_time);
            next_ticks.insert(ident, info.cpu_ticks);
            let delta = self
                .prev_ticks
                .get(&ident)
                .map(|&prev| info.cpu_ticks.saturating_sub(prev))
                .unwrap_or(0);

            let mut key = info.name.to_lowercase();
            let mut label = info.name.clone();
            let mut icon = "applications".to_string();

            let mut cursor = info.pid;
            for _ in 0..8 {
                if let Some(node) = records.get(&cursor) {
                    let (k, l, ic) = map_app_name(&node.name);
                    if !k.is_empty() {
                        key = k.to_string();
                        label = l.to_string();
                        icon = ic.to_string();
                        break;
                    }
                    if node.ppid == 0 || node.ppid == cursor {
                        break;
                    }
                    cursor = node.ppid;
                } else {
                    break;
                }
            }

            let entry = groups.entry(key.clone()).or_insert_with(|| Group {
                key,
                name: label,
                icon,
                cpu: 0.0,
                rss: 0,
                count: 0,
                score: 0.0,
            });
            if elapsed > 0 {
                entry.cpu += (delta as f64) * 100.0 / (elapsed as f64);
            }
            entry.rss += info.rss_bytes;
            entry.count += 1;
        }

        self.prev_ticks = next_ticks;
        self.prev_total = total_cpu;

        let mut rows: Vec<Group> = groups
            .into_values()
            .filter(|g| g.rss > 0 || g.cpu > 0.0)
            .collect();

        let mut next_scores = HashMap::with_capacity(rows.len());
        for g in &mut rows {
            g.cpu = if elapsed > 0 {
                (g.cpu.min(100.0) * 10.0).round() / 10.0
            } else {
                0.0
            };
            let mem_pct = if mem_total > 0 {
                ((g.rss as f64) * 100.0 / (mem_total as f64)).min(100.0)
            } else {
                0.0
            };
            let avg = (g.cpu + mem_pct) / 2.0;
            let prev_score = self.scores.get(&g.key).copied().unwrap_or(avg);
            g.score = avg * 0.35 + prev_score * 0.65;
            next_scores.insert(g.key.clone(), g.score);
        }
        self.scores = next_scores;

        rows.sort_by(|a, b| {
            b.score
                .partial_cmp(&a.score)
                .unwrap_or(std::cmp::Ordering::Equal)
                .then_with(|| b.rss.cmp(&a.rss))
        });
        rows.truncate(6);

        let items: Vec<String> = rows
            .into_iter()
            .map(|g| {
                format!(
                    r#"{{"key":{},"name":{},"icon":{},"appId":"","cpu":{},"gpu":null,"rss":{},"count":{},"score":{:.2}}}"#,
                    json_escape(&g.key),
                    json_escape(&g.name),
                    json_escape(&g.icon),
                    g.cpu,
                    g.rss,
                    g.count,
                    g.score
                )
            })
            .collect();
        format!(r#"{{"ranked":[{}]}}"#, items.join(","))
    }
}

fn main() {
    let want_processes = Arc::new(AtomicBool::new(false));
    let wp_reader = Arc::clone(&want_processes);
    thread::spawn(move || {
        let stdin = io::stdin();
        for line in stdin.lock().lines().map_while(Result::ok) {
            if line.contains("\"processes\":true") || line.contains("\"processes\": true") {
                wp_reader.store(true, Ordering::Relaxed);
            } else if line.contains("\"processes\":false") || line.contains("\"processes\": false") {
                wp_reader.store(false, Ordering::Relaxed);
            }
        }
    });

    let mut prev_cpu = cpu_sample();
    let mut sampler = ProcSampler::new();
    let mut gpu = IntelGpu::new();
    let mut stdout = io::stdout().lock();

    loop {
        thread::sleep(Duration::from_secs(2));
        let cur_cpu = cpu_sample();
        let total_delta = cur_cpu.0.saturating_sub(prev_cpu.0);
        let idle_delta = cur_cpu.1.saturating_sub(prev_cpu.1);
        let cpu_pct = if total_delta > 0 {
            (((total_delta.saturating_sub(idle_delta)) as f64) * 100.0 / (total_delta as f64)).round() as u64
        } else {
            0
        };
        prev_cpu = cur_cpu;

        let (ram_used, ram_total) = meminfo();
        let up = uptime_secs();
        let temp_json = match cpu_temperature() {
            Some(t) => format!("{:.1}", t),
            None => "null".to_string(),
        };
        let gpu_json = gpu.sample_json();
        let disks = format!("[{},{}]", disk_json("System", "/"), disk_json("Home", "/home"));
        let proc_field = if want_processes.load(Ordering::Relaxed) {
            format!(r#","processes":{}"#, sampler.sample(cur_cpu.0, ram_total))
        } else {
            String::new()
        };

        let line = format!(
            r#"{{"cpu":{},"cpuTemperature":{},"ramUsed":{},"ramTotal":{},"uptime":{},"disks":{},"gpu":{},"telemetryReady":true{}}}"#,
            cpu_pct, temp_json, ram_used, ram_total, up, disks, gpu_json, proc_field
        );
        if writeln!(stdout, "{}", line).is_err() || stdout.flush().is_err() {
            break;
        }
    }
}
