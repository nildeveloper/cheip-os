#!/usr/bin/env python3
"""Build the phone's read-only lexicon with jieba 0.42.1 and pypinyin 0.55.0."""
from collections import defaultdict
from pathlib import Path
from importlib.util import find_spec
import re, sys
from pypinyin import lazy_pinyin, pinyin, Style
from fontTools.ttLib import TTFont

def generate(font, dest):
    allowed = TTFont(font).getBestCmap()
    wordlist = Path(find_spec("jieba").origin).with_name("dict.txt")
    table = defaultdict(dict)
    def put(key, word, score):
        if re.fullmatch("[a-z]{1,24}", key) and all(ord(ch) in allowed for ch in word):
            table[key][word] = max(score, table[key].get(word, -1))
    for row in wordlist.read_text().splitlines():
        word, freq, _ = row.split()
        if 2 <= len(word) <= 5 and int(freq) >= 70 and re.fullmatch("[一-鿿]+",word):
            put("".join(lazy_pinyin(word)),word,int(freq))
        elif len(word) == 1 and '一' <= word <= '鿿':
            put(lazy_pinyin(word)[0],word,int(freq))
    for n in range(0x4e00,0xa000):
        for key in pinyin(chr(n),style=Style.NORMAL,heteronym=True)[0]:
            put(key,chr(n),0)
    for key, words in {
        "ni":"你呢尼泥拟逆", "hao":"好号浩毫豪", "wo":"我握窝", "ta":"他她它",
        "shi":"是时事十市使式试实", "de":"的得地", "le":"了乐", "zai":"在再",
        "ma":"吗妈马嘛", "bu":"不部步", "zhong":"中种重", "guo":"国过果",
        "wen":"文问闻温", "lv":"绿旅吕律", "nv":"女", "xing":"行性星型",
        "hang":"行航杭", "zhang":"张章长", "he":"和喝河", "a":"啊阿",
        "yi":"一以已意", "ne":"呢", "yu":"于与语雨鱼", "yue":"月约越",
    }.items():
        for i,ch in enumerate(words): put(key,ch,20000000-i)
    for word in "你好 你好吗 谢谢 谢谢你 再见 中国 中文 中国人 简体中文 中文输入法 拼音 输入法 手机 系统 蓝牙 音乐 你好世界 晚安 早上好 明天 今天 下午 晚上 现在 收到 好的 没问题 可以 测试 微信 北京 上海 重庆 银行 长安 设置 相机 手电筒 网络 浏览器 无线网络 通知栏 锁屏 地图 卫星定位 设备 驱动 电池 旋转 屏幕 我们 朋友 爱你 我爱你".split():
        put("".join(lazy_pinyin(word)),word,10000000)
    with Path(dest).open("w") as f:
        for key, ranked in sorted(table.items()):
            print(key,*sorted(ranked,key=lambda s:(-ranked[s],s)),file=f)
if __name__ == "__main__":
    generate(*sys.argv[1:])
