# App screenshot gallery (progress branch, never merged)

The master progress file is `ui-polish/PROGRESS.md` on the same branch name in `aaronified/tippani`.

```bash
mkdir -p test/review && cp ui-polish/review/* test/review/
python3 test/review/make_fonts.py
TIPPANI_REVIEW=1 flutter test test/review/review_gallery_test.dart   # build/review/gallery, manifest.tsv, findings.txt, seen.txt
env -u http_proxy -u HTTP_PROXY TIPPANI_REVIEW=1 flutter test test/review/review_missing_test.dart   # screens that need fakes that answer
```
