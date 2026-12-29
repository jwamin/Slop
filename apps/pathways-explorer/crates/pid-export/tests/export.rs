use serde_json::{json, Value};
use std::{
    collections::HashSet,
    fs,
    io::BufReader,
    path::{Path, PathBuf},
    process::{Command, Output},
};

/// An empty place for one test to use.
fn scratch(name: &str) -> PathBuf {
    let path = Path::new(env!("CARGO_TARGET_TMPDIR")).join(name);
    let _ = fs::remove_dir_all(&path);
    fs::create_dir_all(&path).unwrap();
    path
}

fn run(app: &Path, out: &Path) -> Output {
    Command::new(env!("CARGO_BIN_EXE_pid-export"))
        .args([app, out])
        .output()
        .unwrap()
}

fn read(path: &Path) -> Value {
    serde_json::from_slice(&fs::read(path).unwrap()).unwrap()
}

#[test]
fn bad_app_path_fails() {
    let dir = scratch("bad-path");
    let (app, out) = (dir.join("Missing.app"), dir.join("out"));
    let result = run(&app, &out);
    assert!(!result.status.success());
    let error = String::from_utf8_lossy(&result.stderr);
    assert!(error.contains("Missing.app"), "{error}");
    assert!(!out.exists());
}

#[test]
fn refuses_a_folder_that_is_not_empty() {
    let dir = scratch("not-empty");
    fs::write(dir.join("keep"), "mine").unwrap();
    let result = run(&dir.join("Missing.app"), &dir);
    assert!(!result.status.success());
    let error = String::from_utf8_lossy(&result.stderr);
    assert!(error.contains("is not empty"), "{error}");
    assert_eq!(fs::read_dir(&dir).unwrap().count(), 1);
}

fn keys(value: &Value) -> Vec<&str> {
    let mut keys: Vec<&str> = value
        .as_object()
        .expect("an object")
        .keys()
        .map(String::as_str)
        .collect();
    keys.sort_unstable();
    keys
}

fn check_index(index: &Value) {
    assert_eq!(
        keys(index),
        ["game", "levels", "sets", "speakers", "ui", "zoom"]
    );
    assert_eq!(
        keys(&index["ui"]),
        [
            "items",
            "map_note",
            "monsters",
            "pick_speaker",
            "pick_square",
            "tab_game",
            "tab_level",
            "tab_pictures",
            "tab_speakers",
            "tab_square",
        ]
    );
    assert_eq!(
        index["zoom"],
        json!({ "min": 8, "max": 56, "step": 8, "start": 24, "pictures_from": 40 })
    );
    assert_eq!(keys(&index["levels"][0]), ["label", "text"]);
    let group = &index["speakers"][0];
    assert_eq!(keys(group), ["heading", "rows"]);
    assert_eq!(
        keys(&group["rows"][0]),
        ["label", "level", "text", "x", "y"]
    );
    let set = &index["sets"][0];
    assert_eq!(keys(set), ["label", "pictures"]);
    assert_eq!(keys(&set["pictures"][0]), ["caption", "src"]);
}

fn check_level(level: &Value) {
    assert_eq!(keys(level), ["marks", "picture", "pictures", "squares"]);
    let squares = level["squares"].as_array().unwrap();
    assert_eq!(squares.len(), 1024);

    for (key, shown) in level["pictures"].as_object().unwrap() {
        let (x, y) = key.split_once(',').expect("x,y");
        let (x, y): (usize, usize) = (x.parse().unwrap(), y.parse().unwrap());
        assert!(x < 32 && y < 32, "{key}");
        let text = squares[y * 32 + x].as_str().unwrap();
        assert!(text.starts_with(&format!("Square {x}, {y}\n")), "{key}");
        for picture in shown.as_array().unwrap() {
            assert_eq!(keys(picture), ["caption", "src"]);
        }
    }

    let mut monsters_begun = false;
    for mark in level["marks"].as_array().unwrap() {
        assert_eq!(keys(mark), ["dot", "layer", "picture"]);
        match mark["layer"].as_str().unwrap() {
            "items" => assert!(!monsters_begun, "items are painted first"),
            "monsters" => monsters_begun = true,
            other => panic!("unknown layer {other}"),
        }
        let dot = &mark["dot"];
        assert_eq!(keys(dot), ["colour", "r", "x", "y"]);
        assert!(["x", "y", "r"].iter().all(|k| dot[*k].is_f64()));
        let colour = dot["colour"].as_str().unwrap();
        assert!(colour.len() == 7 && colour.starts_with('#'), "{colour}");
        let picture = &mark["picture"];
        if !picture.is_null() {
            assert_eq!(keys(picture), ["h", "src", "w", "x", "y"]);
            assert!(picture["src"].is_string());
            assert!(["x", "y", "w", "h"].iter().all(|k| picture[*k].is_f64()));
        }
    }
}

/// Every value under a `src` or `picture` key that is a string.
fn sources<'a>(value: &'a Value, found: &mut HashSet<&'a str>) {
    match value {
        Value::Object(map) => {
            for (key, v) in map {
                match v.as_str() {
                    Some(s) if key == "src" || key == "picture" => {
                        found.insert(s);
                    }
                    _ => sources(v, found),
                }
            }
        }
        Value::Array(list) => list.iter().for_each(|v| sources(v, found)),
        _ => {}
    }
}

#[cfg(unix)]
#[test]
fn write_errors_name_the_path() {
    use std::os::unix::fs::PermissionsExt;
    let Some(app) = std::env::var_os("PID_APP") else {
        eprintln!("skipped: set PID_APP to the .app directory");
        return;
    };
    let out = scratch("read-only");
    let mode = |m| fs::set_permissions(&out, fs::Permissions::from_mode(m)).unwrap();
    mode(0o500);
    // Permissions do not stop root.
    if fs::write(out.join("probe"), "").is_ok() {
        return;
    }
    let result = run(Path::new(&app), &out);
    mode(0o700);
    assert!(!result.status.success());
    let error = String::from_utf8_lossy(&result.stderr);
    let folder = out.join("img");
    assert!(error.contains(&folder.display().to_string()), "{error}");
}

#[test]
fn exports_the_game() {
    let Some(app) = std::env::var_os("PID_APP") else {
        eprintln!("skipped: set PID_APP to the .app directory");
        return;
    };
    let out = scratch("export");
    let result = run(Path::new(&app), &out);
    assert!(
        result.status.success(),
        "{}",
        String::from_utf8_lossy(&result.stderr)
    );

    let index = read(&out.join("index.json"));
    check_index(&index);
    assert_eq!(index["levels"].as_array().unwrap().len(), 25);
    let rows: usize = index["speakers"]
        .as_array()
        .unwrap()
        .iter()
        .map(|g| g["rows"].as_array().unwrap().len())
        .sum();
    assert_eq!(rows, 28);

    let mut files = vec![index];
    for level in 0..25 {
        let data = read(&out.join(format!("levels/{level}.json")));
        check_level(&data);
        files.push(data);
    }
    let mut named = HashSet::new();
    files.iter().for_each(|f| sources(f, &mut named));
    let written = fs::read_dir(out.join("img")).unwrap().count();
    assert_eq!(named.len(), written);
    for src in named {
        let file = BufReader::new(fs::File::open(out.join(src)).unwrap());
        let mut reader = png::Decoder::new(file).read_info().unwrap();
        let mut buffer = vec![0; reader.output_buffer_size().unwrap()];
        reader.next_frame(&mut buffer).unwrap();
    }
    fs::remove_dir_all(&out).unwrap();
}
