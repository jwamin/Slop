//! What the dead say: the `scri` resources.
//!
//! A script is a small program. This runs it the way the game does (the
//! routine at 0x10001a013), trying every keyword, to find what each one says.
use crate::{bad, be16, be32, mac_roman, take, Result};
use std::collections::{HashSet, VecDeque};

const MAX_STEPS: usize = 500;
const MAX_STATES: usize = 500;

/// Something said in answer to nothing: the opening of a visit.
pub struct Greeting {
    /// `None` for the first visit in ordinary conditions.
    pub when: Option<String>,
    /// The game picks one of these at random.
    pub lines: Vec<String>,
}

pub struct Reply {
    /// Keywords that all lead to this answer.
    pub words: Vec<String>,
    /// What has to be true for it, if it is not simply available.
    pub when: Option<String>,
    /// The game picks one of these at random.
    pub lines: Vec<String>,
}

pub struct Conversation {
    /// Which party the speaker came with.
    pub faction: &'static str,
    /// What the speaker is called, if they ever say.
    pub name: Option<&'static str>,
    pub greetings: Vec<Greeting>,
    pub replies: Vec<Reply>,
    /// Answers to words the speaker does not know.
    pub otherwise: Vec<String>,
    /// Lines in the script that running it never reaches: nothing leads to
    /// them, or they wait on a memory that is never set.
    pub unused: Vec<String>,
}

/// The two conditions a script can ask about.
#[derive(Clone, Copy)]
struct Scene {
    sealed: bool,
    dark: bool,
    label: Option<&'static str>,
}

const SCENES: [Scene; 3] = [
    Scene {
        sealed: false,
        dark: false,
        label: None,
    },
    Scene {
        sealed: false,
        dark: true,
        label: Some("with no light"),
    },
    Scene {
        sealed: true,
        dark: false,
        label: Some("while the doors are locked"),
    },
];

/// Names as the speakers give them in their own lines.
pub fn name(code: u8) -> Option<&'static str> {
    Some(match code {
        2 => "Gunther",
        4 => "Hans",
        6 => "Claude",
        7 => "Joachim",
        8 => "Behrens",
        11 => "Walter",
        15 => "Friedrich",
        16 => "Muller",
        17 => "Thomas",
        18 => "John",
        19 => "Ed",
        21 => "Sean",
        23 => "Steven",
        24 => "Greg",
        25 => "Pedro",
        26 => "Juan",
        27 => "Javier",
        _ => return None,
    })
}

struct Script {
    /// The decoded resource; all offsets are into this.
    d: Vec<u8>,
    start: usize,
    strings: Vec<String>,
}

/// Where a script stops: waiting for a word at `at`, or finished.
struct Stop {
    said: Vec<String>,
    at: Option<usize>,
    flags: u16,
}

impl Script {
    fn jump(&self, from: usize, offset_at: usize) -> Result<usize> {
        let offset = be16(&self.d, offset_at)? as i16;
        from.checked_add_signed(offset as isize)
            .ok_or_else(|| bad("script jumps before its start"))
    }

    fn string(&self, i: usize) -> Result<String> {
        self.strings
            .get(i)
            .cloned()
            .ok_or_else(|| bad(format!("script has no string {i}")))
    }

    fn run(&self, mut at: usize, mut flags: u16, scene: Scene) -> Result<Stop> {
        // Each line replaces the last on screen, so only the final one is read.
        let mut said = Vec::new();
        for _ in 0..MAX_STEPS {
            match take(&self.d, at, 1)?[0] {
                0 => {
                    let holds = match &be32(&self.d, at + 2)?.to_be_bytes() {
                        b"lock" => scene.sealed,
                        b"dark" => scene.dark,
                        _ => false,
                    };
                    at = if holds {
                        self.jump(at, at + 6)?
                    } else {
                        at + 8
                    };
                }
                1 => {
                    let holds = be16(&self.d, at + 2)? & flags == be16(&self.d, at + 4)?;
                    at = if holds {
                        self.jump(at, at + 6)?
                    } else {
                        at + 8
                    };
                }
                2 => {
                    let choices = take(&self.d, at + 1, 1)?[0] as usize;
                    let first = be16(&self.d, at + 2)? as usize;
                    said = (first..first + choices)
                        .map(|i| self.string(i))
                        .collect::<Result<_>>()?;
                    at += 4;
                }
                3 => {
                    return Ok(Stop {
                        said,
                        at: Some(at),
                        flags,
                    })
                }
                4 => {
                    flags |= be16(&self.d, at + 2)? & be16(&self.d, at + 4)?;
                    at += 6;
                }
                5 => {
                    return Ok(Stop {
                        said,
                        at: None,
                        flags,
                    })
                }
                op => return Err(bad(format!("unknown script operation {op}"))),
            }
        }
        Err(bad("script does not stop"))
    }

    /// Every line the program is able to show, reachable or not.
    fn all_lines(&self) -> Result<Vec<String>> {
        let table = be16(&self.d, 4)? as usize;
        let mut lines = Vec::new();
        let mut at = self.start;
        while at < table {
            let d = take(&self.d, at, 1)?[0];
            at += match d {
                0 | 1 => 8,
                2 => {
                    let choices = take(&self.d, at + 1, 1)?[0] as usize;
                    let first = be16(&self.d, at + 2)? as usize;
                    for i in first..first + choices {
                        lines.push(self.string(i)?);
                    }
                    4
                }
                3 => {
                    let counts = take(&self.d, at + 1, 2)?;
                    6 + 2 * (counts[0] as usize + counts[1] as usize)
                }
                4 => 6,
                5 if self.d.get(at + 2..at + 6) == Some(b"STOP") => 6,
                5 => 2,
                op => return Err(bad(format!("unknown script operation {op}"))),
            };
        }
        Ok(lines)
    }

    /// The keywords awaited at `at`, each with where it leads, and where
    /// anything else leads.
    fn choices(&self, at: usize) -> Result<(Vec<(String, usize)>, usize)> {
        let counts = take(&self.d, at + 1, 2)?;
        let count = counts[0] as usize + counts[1] as usize;
        let first = be16(&self.d, at + 4)? as usize;
        let words = (0..count)
            .map(|i| Ok((self.string(first + i)?, self.jump(at, at + 6 + 2 * i)?)))
            .collect::<Result<_>>()?;
        Ok((words, at + 6 + 2 * count))
    }
}

fn script(resource: &[u8]) -> Result<Script> {
    // Each byte is XORed with its position minus two.
    let d: Vec<u8> = resource
        .iter()
        .enumerate()
        .map(|(i, b)| b ^ (i as u8).wrapping_sub(2))
        .collect();
    if be16(&d, 6)? != 1 {
        return Err(bad("unsupported script version"));
    }
    let start = 4 + be16(&d, 8)? as usize;
    let table = be16(&d, 4)? as usize;
    let strings = d
        .get(table..)
        .ok_or_else(|| bad("script has no strings"))?
        .split(|&b| b == 0)
        .map(|s| mac_roman(s).replace('\r', " "))
        .collect();
    Ok(Script { d, start, strings })
}

fn join(a: Option<&str>, b: Option<String>) -> Option<String> {
    match (a, b) {
        (Some(a), Some(b)) => Some(format!("{a}, {b}")),
        (Some(a), None) => Some(a.to_string()),
        (None, b) => b,
    }
}

/// `flags` is this speaker's memory when a new game starts.
pub fn parse(resource: &[u8], flags: u16) -> Result<Conversation> {
    let s = script(resource)?;
    let head = take(&s.d, 10, 4)?;
    let faction = match head {
        b"nazi" => "German expedition",
        b"cubn" => "Javier’s treasure hunters",
        b"dude" => "Your team",
        _ => "Unknown faction",
    };
    let mut c = Conversation {
        faction,
        name: None,
        greetings: Vec::new(),
        replies: Vec::new(),
        otherwise: Vec::new(),
        unused: Vec::new(),
    };
    // Speakers who object to light say different things with and without it.
    let asks_about_light = resource
        .iter()
        .enumerate()
        .map(|(i, b)| b ^ (i as u8).wrapping_sub(2))
        .collect::<Vec<_>>()
        .windows(4)
        .any(|w| w == b"dark");
    // A line already listed for a word is not repeated under other conditions.
    let mut answered = HashSet::new();
    let mut greeted = HashSet::new();

    for mut scene in SCENES {
        if asks_about_light && !scene.sealed && !scene.dark {
            scene.label = Some("with a light");
        }
        let mut queue = VecDeque::new();
        let mut states = HashSet::new();
        let mut visits = HashSet::new();
        let mut visit_with = vec![(flags, false)];
        loop {
            // A new visit starts over, keeping whatever flags were set.
            while let Some((flags, later)) = visit_with.pop() {
                if !visits.insert(flags) {
                    continue;
                }
                let stop = s.run(s.start, flags, scene)?;
                if !stop.said.is_empty() && greeted.insert(stop.said.clone()) {
                    let later = later.then(|| "on a later visit".to_string());
                    c.greetings.push(Greeting {
                        when: join(scene.label, later),
                        lines: stop.said,
                    });
                }
                visit_with.push((stop.flags, true));
                if let Some(at) = stop.at {
                    queue.push_back((at, stop.flags, None::<String>));
                }
            }
            let Some((at, flags, after)) = queue.pop_front() else {
                break;
            };
            if states.len() >= MAX_STATES || !states.insert((at, flags)) {
                continue;
            }
            let (words, fallback) = s.choices(at)?;
            for (word, target) in &words {
                let stop = s.run(*target, flags, scene)?;
                if !stop.said.is_empty() && answered.insert((word.clone(), stop.said.clone())) {
                    let after = after.as_ref().map(|w| format!("after “{w}”"));
                    let when = join(scene.label, after);
                    match c
                        .replies
                        .iter_mut()
                        .find(|r| r.when == when && r.lines == stop.said)
                    {
                        Some(r) => r.words.push(word.clone()),
                        None => c.replies.push(Reply {
                            words: vec![word.clone()],
                            when,
                            lines: stop.said.clone(),
                        }),
                    }
                }
                visit_with.push((stop.flags, true));
                if let Some(next) = stop.at {
                    // Coming back to the same question adds nothing to the path.
                    let after = if next == at {
                        after.clone()
                    } else {
                        Some(word.clone())
                    };
                    queue.push_back((next, stop.flags, after));
                }
            }
            let stop = s.run(fallback, flags, scene)?;
            for line in stop.said {
                if !c.otherwise.contains(&line) {
                    c.otherwise.push(line);
                }
            }
            visit_with.push((stop.flags, true));
            if let Some(next) = stop.at {
                queue.push_back((next, stop.flags, after));
            }
        }
    }
    for line in s.all_lines()? {
        let said = c.greetings.iter().any(|g| g.lines.contains(&line))
            || c.replies.iter().any(|r| r.lines.contains(&line))
            || c.otherwise.contains(&line);
        if !said && !c.unused.contains(&line) {
            c.unused.push(line);
        }
    }
    Ok(c)
}
