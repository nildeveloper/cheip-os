// SPDX-License-Identifier: GPL-3.0-or-later
//! Read-only, offline Pinyin. Each sorted row is "spelling word word ...".
const WORDS: &str = include_str!("pinyin.txt");
const PAGE: usize = 4;
const LIMIT: usize = 24;

// Search byte offsets without allocating an index or copying the dictionary.
fn find(key: &str) -> Option<&'static str> {
    let (mut lo, mut hi) = (0, WORDS.len());
    while lo < hi {
        let mut mid = lo + (hi - lo) / 2;
        while mid > lo && WORDS.as_bytes()[mid - 1] != b'\n' { mid -= 1; }
        let row = WORDS[mid..].lines().next()?;
        let (spelling, text) = row.split_once(' ')?;
        match spelling.cmp(key) {
            std::cmp::Ordering::Less => lo = mid + row.len() + 1,
            std::cmp::Ordering::Greater => hi = mid,
            std::cmp::Ordering::Equal => return Some(text),
        }
    }
    None
}

#[derive(Default)]
pub struct Composition {
    pub raw: String,
    page: usize,
}

impl Composition {
    fn matches(&self) -> (usize, &'static str) {
        for len in (1..=self.raw.len()).rev() {
            if let Some(list) = find(&self.raw[..len]) { return (len, list); }
        }
        (0, "")
    }
    pub fn candidates(&self) -> Vec<&'static str> {
        self.matches().1.split_ascii_whitespace().skip(self.page * PAGE).take(PAGE).collect()
    }
    // Never log or persist the composition. A page wraps to its start.
    pub fn input(&mut self, key: &str) -> Option<String> {
        let mut commit = None;
        match key {
            "cancel" => self.raw.clear(),
            "back" => { self.raw.pop(); }
            "next" => {
                self.page += 1;
                if self.candidates().is_empty() { self.page = 0; }
                return None;
            }
            "literal" => commit = Some(std::mem::take(&mut self.raw)),
            "0" | "1" | "2" | "3" => {
                let (used, list) = self.matches();
                let n = self.page * PAGE + (key.as_bytes()[0] - b'0') as usize;
                if let Some(word) = list.split_ascii_whitespace().nth(n) {
                    commit = Some(word.to_owned());
                    self.raw.drain(..used);
                }
            }
            _ if key.len() == 1 && key.as_bytes()[0].is_ascii_lowercase() => {
                if self.raw.len() < LIMIT { self.raw.push_str(key); }
            }
            _ => return None,
        }
        self.page = 0;
        commit.filter(|text| !text.is_empty())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn type_in(s: &str) -> Composition {
        let mut c = Composition::default();
        for i in 0..s.len() { c.input(&s[i..i+1]); }
        c
    }
    #[test]
    fn whole_dictionary() {
        let mut prev = "";
        for row in WORDS.lines() {
            let (key, words) = row.split_once(' ').unwrap();
            assert!(key > prev && key.len() <= LIMIT && key.bytes().all(|b| b.is_ascii_lowercase()));
            assert_eq!(find(key), Some(words));
            prev = key;
        }
    }
    #[test]
    fn words_and_remainder() {
        for (key, value) in [("nihao","你好"),("zhongwen","中文"),("zhongguo","中国"),("nv","女"),("lv","绿")] {
            assert_eq!(type_in(key).input("0").as_deref(),Some(value));
        }
        let mut c = type_in("nihaozhongguo");
        assert_eq!(c.input("0").unwrap(),"你好");
        assert_eq!(c.input("0").unwrap(),"中国");
        assert!(c.raw.is_empty());
    }
    #[test]
    fn edit() {
        let mut c = type_in("shi");
        let first = c.candidates();
        c.input("next");
        assert_ne!(c.candidates(),first);
        c.input("back");
        assert_eq!(c.input("literal").unwrap(),"sh");
        c.input("a");
        c.input("cancel");
        assert!(c.candidates().is_empty());
        assert_eq!(type_in(&"a".repeat(30)).raw.len(),LIMIT);
    }
}
