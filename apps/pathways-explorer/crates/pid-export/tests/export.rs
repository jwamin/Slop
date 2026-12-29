use serde_json::Value;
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
        assert_eq!(data["squares"].as_array().unwrap().len(), 1024);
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
