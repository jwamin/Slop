//! What the dead say: the `scri` resources.
//!
//! Only the text is read. Which topic leads to which line is held in the
//! script's bytecode, which is not decoded here.
use crate::mac_roman;

pub struct Conversation {
    pub group: &'static str,
    /// Words the speaker reacts to.
    pub topics: Vec<String>,
    /// Lines, in the order they are stored.
    pub lines: Vec<String>,
}

/// `None` for a script with no text.
pub fn parse(script: &[u8]) -> Option<Conversation> {
    // Each byte is XORed with its position minus two.
    let plain: Vec<u8> = script
        .iter()
        .enumerate()
        .map(|(i, b)| b ^ (i as u8).wrapping_sub(2))
        .collect();
    let head = &plain[..plain.len().min(40)];
    let has = |tag: &[u8]| head.windows(tag.len()).any(|w| w == tag);
    let group = if has(b"nazi") {
        "German expedition"
    } else if has(b"cubn") {
        "Spanish-speaking group"
    } else if has(b"dude") {
        "Your team"
    } else {
        "Unknown group"
    };

    let (mut topics, mut lines) = (Vec::new(), Vec::<String>::new());
    for chunk in plain.split(|&b| b == 0) {
        // Bytecode can precede a string; keep what follows its last control byte.
        let tail = chunk
            .rsplit(|&b| b < 0x20 && b != b'\r')
            .next()
            .unwrap_or_default();
        let tail = tail.strip_prefix(b"STOP").unwrap_or(tail);
        let letters = tail.iter().filter(|b| b.is_ascii_alphabetic()).count();
        if tail.len() < 3 || letters * 10 < tail.len() * 6 {
            continue;
        }
        let text = mac_roman(tail);
        let sentence = text.starts_with(|c: char| c.is_uppercase() || c == '.')
            && text.ends_with(['.', '?', '!', '…', '”']);
        let topic = text.len() <= 20
            && text
                .chars()
                .all(|c| c.is_ascii_lowercase() || " '-".contains(c));
        if sentence && !lines.contains(&text) {
            lines.push(text);
        } else if topic && !topics.contains(&text) {
            topics.push(text);
        }
    }
    (!lines.is_empty()).then_some(Conversation {
        group,
        topics,
        lines,
    })
}
