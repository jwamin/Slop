//! The application icon: the Nuclear Device, whose delivery is the mission,
//! drawn from the player's own copy of the game.
use crate::pictures::{self, upscale};
use pid_data::{shapes::Sprite, Game};

pub const SIZE: usize = 256;
/// Item type of the Nuclear Device.
const DEVICE: u16 = 16;
/// The longest side of the picture on the tile.
const ART: f64 = 204.0;
const MARGIN: f64 = 12.0;
const CORNER: f64 = 52.0;
const BACKGROUND: [f64; 3] = [28.0, 26.0, 34.0];

pub fn icon(game: &Game) -> Option<Sprite> {
    let art = pictures::original(game, pictures::Art::Item(DEVICE))?;
    let art = upscale(art.width, art.height, art.rgba, 2);
    let (left, top, width, height) = bounds(&art)?;
    let step = width.max(height) as f64 / ART;
    let x0 = (SIZE as f64 - width as f64 / step) / 2.0;
    let y0 = (SIZE as f64 - height as f64 / step) / 2.0;

    let mut rgba = Vec::with_capacity(SIZE * SIZE * 4);
    for y in 0..SIZE {
        for x in 0..SIZE {
            // Average the part of the picture that falls on this pixel.
            let mut sum = [0.0; 4];
            const N: usize = 4;
            for (i, j) in (0..N * N).map(|k| (k % N, k / N)) {
                let u = (x as f64 + (i as f64 + 0.5) / N as f64 - x0) * step;
                let v = (y as f64 + (j as f64 + 0.5) / N as f64 - y0) * step;
                if u < 0.0 || v < 0.0 || u >= width as f64 || v >= height as f64 {
                    continue;
                }
                let at = ((top + v as usize) * art.width + left + u as usize) * 4;
                let alpha = art.rgba[at + 3] as f64 / 255.0;
                for (total, &value) in sum.iter_mut().zip(&art.rgba[at..at + 3]) {
                    *total += value as f64 * alpha;
                }
                sum[3] += alpha;
            }
            let samples = (N * N) as f64;
            let cover = sum[3] / samples;
            for c in 0..3 {
                let mixed = sum[c] / samples + BACKGROUND[c] * (1.0 - cover);
                rgba.push(mixed.round() as u8);
            }
            rgba.push((tile(x as f64 + 0.5, y as f64 + 0.5) * 255.0).round() as u8);
        }
    }
    Some(Sprite {
        width: SIZE,
        height: SIZE,
        rgba,
    })
}

/// Left, top, width and height of what is not transparent.
fn bounds(s: &Sprite) -> Option<(usize, usize, usize, usize)> {
    let solid: Vec<(usize, usize)> = (0..s.width * s.height)
        .filter(|i| s.rgba[i * 4 + 3] > 0)
        .map(|i| (i % s.width, i / s.width))
        .collect();
    let left = solid.iter().map(|p| p.0).min()?;
    let top = solid.iter().map(|p| p.1).min()?;
    let right = solid.iter().map(|p| p.0).max()?;
    let bottom = solid.iter().map(|p| p.1).max()?;
    Some((left, top, right - left + 1, bottom - top + 1))
}

/// How much of a pixel the rounded square behind the picture covers.
fn tile(x: f64, y: f64) -> f64 {
    let half = SIZE as f64 / 2.0;
    let inner = half - MARGIN - CORNER;
    let dx = ((x - half).abs() - inner).max(0.0);
    let dy = ((y - half).abs() - inner).max(0.0);
    (CORNER + 0.5 - dx.hypot(dy)).clamp(0.0, 1.0)
}
