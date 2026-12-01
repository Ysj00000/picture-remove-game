"""Collect candidate Pixabay illustration previews through the OFFICIAL Pixabay API.

API key: put it in the environment variable PIXABAY_API_KEY or in tools/pixabay_key.txt
(that file is git-ignored; never commit or paste the key anywhere public).

Usage:  python tools/scrape_pixabay_api.py
Adds to tools/cand/ (images) and tools/cand/manifest.tsv (id, category, query, path).
Limits (Pixabay docs): 100 requests / 60 s, max 500 hits per query. Previews are 640px
(`webformatURL`), downloaded once and stored locally as the API terms require.
"""
import concurrent.futures
import json
import os
import sys
import time
import urllib.parse
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "cand")
QUERIES = {
    "landscape": ["풍경", "산", "바다", "숲", "호수", "사막", "눈 덮인", "일몰", "밤하늘", "시골", "도시", "마을",
                   "성", "등대", "다리", "섬", "폭포", "들판", "꽃밭", "가을", "강", "초원", "해변", "겨울", "봄",
                   "여름", "절", "우주", "하늘", "정원", "계곡", "빙하", "화산", "항구", "농장", "오두막"],
    "people": ["사람", "소녀", "소년", "가족", "어린이", "우주비행사", "요리사", "음악가", "농부", "여행자",
                "의사", "소방관", "마법사", "공주", "기사", "댄서", "운동선수", "어부", "선생님", "탐험가"],
    "objects": ["자전거", "자동차", "기차", "배", "비행기", "열기구", "램프", "시계", "책", "의자", "우산", "커피",
                 "케이크", "과일", "집", "기타", "카메라", "모자", "신발", "가방", "꽃병", "풍차", "트럭", "버스",
                 "로봇", "선물", "피아노", "텐트", "열쇠", "등대", "범선", "오토바이", "트랙터", "전화기", "주전자"],
}
PAGES = 3
PER_PAGE = 200


def get_key():
    key = os.environ.get("PIXABAY_API_KEY", "").strip()
    if not key:
        path = os.path.join(HERE, "pixabay_key.txt")
        if os.path.exists(path):
            key = open(path, encoding="utf-8-sig").read().strip()
    if not key:
        sys.exit("No API key: set PIXABAY_API_KEY or create tools/pixabay_key.txt")
    return key


def fetch(url, binary=False):
    req = urllib.request.Request(url, headers={"User-Agent": "picture-remove-stage-tool/1.0"})
    with urllib.request.urlopen(req, timeout=30) as r:
        data = r.read()
    return data if binary else data.decode("utf-8")


def main():
    key = get_key()
    os.makedirs(OUT, exist_ok=True)
    manifest = os.path.join(OUT, "manifest.tsv")
    cand = {}
    if os.path.exists(manifest):
        for line in open(manifest, encoding="utf-8"):
            p = line.rstrip("\n").split("\t")
            if len(p) >= 4:
                cand[p[0]] = (p[1], p[2], p[3])
    requests_done = 0
    window_start = time.time()
    for cat, qs in ({} if os.environ.get("SKIP_SEARCH") else QUERIES).items():
        for q in qs:
            for pg in range(1, PAGES + 1):
                # stay well below 100 requests per 60 s
                requests_done += 1
                if requests_done % 80 == 0:
                    wait = 62 - (time.time() - window_start)
                    if wait > 0:
                        time.sleep(wait)
                    window_start = time.time()
                url = "https://pixabay.com/api/?" + urllib.parse.urlencode({
                    "key": key, "q": q, "lang": "ko", "image_type": "illustration", "editors_choice": "true",
                    "safesearch": "true", "per_page": PER_PAGE, "page": pg, "order": "popular"})
                try:
                    data = json.loads(fetch(url))
                except Exception as e:  # noqa: BLE001
                    print("ERR", q, pg, str(e)[:80], file=sys.stderr)
                    break
                hits = data.get("hits", [])
                n = 0
                for h in hits:
                    pid = str(h["id"])
                    if pid in cand:
                        continue
                    cand[pid] = (cat, q, h["webformatURL"])
                    n += 1
                print(cat, q, pg, "+%d (total %d)" % (n, len(cand)), flush=True)
                if len(hits) < PER_PAGE:
                    break
    with open(manifest, "w", encoding="utf-8") as f:
        for pid, (cat, q, url) in cand.items():
            f.write("%s\t%s\t%s\t%s\n" % (pid, cat, q, url))

    def dl(item):
        pid, (cat, q, url) = item
        full = url if url.startswith("http") else "https://cdn.pixabay.com/photo/" + url
        ext = full.rsplit(".", 1)[1].split("?")[0]
        dst = os.path.join(OUT, "%s_%s.%s" % (cat[0], pid, ext))
        if os.path.exists(dst):
            return 0
        data = None
        for attempt in range(4):
            try:
                data = fetch(full, binary=True)
                break
            except Exception as e:  # noqa: BLE001
                time.sleep(3 * (attempt + 1))   # back off when the CDN says "too many requests"
                err = str(e)[:60]
        if data is None:
            print("DLERR", pid, err, file=sys.stderr)
            return 0
        time.sleep(0.15)
        with open(dst, "wb") as f:
            f.write(data)
        return len(data)

    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as ex:
        total = sum(ex.map(dl, cand.items()))
    print("downloaded %.1f MB, %d candidates in manifest" % (total / 1e6, len(cand)))


if __name__ == "__main__":
    main()
