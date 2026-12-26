#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the exact FemtoVG copy loop on 32-bit ARM using rustc and qemu-arm."""
from pathlib import Path
import subprocess
import sys
import tempfile

src = (Path(sys.argv[1]) / 'src/clip/fill.rs').read_text()
start = src.index('if new[0] != old[0] {', src.index('pub(crate) fn grow('))
end = src.index('self.pixels = pixels;', start) + len('self.pixels = pixels;')
loop = src[start:end] + '\n}'
test = """
struct Atlas { pixels: Vec<u8> }
impl Atlas {
    #[inline(never)]
    fn grow(&mut self, old: [usize;2], new: [usize;2]) {
        LOOP
    }
}
fn main() {
    assert_eq!(usize::BITS, 32);
    for rows in [1usize, 511, 1024, 2047, 2048] {
        let source: Vec<u8> = (0..1024 * rows).map(|i| (i % 251) as u8).collect();
        let mut a = Atlas { pixels: source.clone() };
        a.grow([1024, 2048], [2048, 2048]);
        assert_eq!(a.pixels.len(), 2048 * rows);
        for (before, after) in source.chunks_exact(1024).zip(a.pixels.chunks_exact(2048)) {
            assert_eq!(&after[..1024], before);
            assert!(after[1024..].iter().all(|x| *x == 0));
        }
        println!("PASS {rows} rows");
    }
}
""".replace('LOOP', loop)
with tempfile.TemporaryDirectory() as tmp:
    binary = Path(tmp) / 'atlas'
    subprocess.run(['rustc', '--edition=2021', '--target=armv7-unknown-linux-musleabihf',
                    '-Clinker=rust-lld', '-Copt-level=1', '-Coverflow-checks=off',
                    '-o', binary, '-'], input=test, text=True, check=True)
    sys.exit(subprocess.run(['qemu-arm', '-cpu', 'cortex-a7', binary]).returncode)
