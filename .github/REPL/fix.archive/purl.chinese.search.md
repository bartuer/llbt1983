# purl: accept Chinese queries -- measured, and the one feature to add

Date 2026-11-17, helix `chathook` session.  Trigger: chathook second-provider research (Feishu / WeChat / DingTalk /
Tencent Meeting, chathook `.github/REPL/12.second.provider.research.org.txt`).  The user asked whether purl + prg
could do that research alone.  Split agreed: **purl fetches, prg reasons/ranks** (`/prg ask` over the fetched
folder).  The only gap is that purl cannot take a Chinese question.

## Verdict

| Step | Today | Fix |
|---|---|---|
| fetch a known Feishu doc URL | empty JS shell (7.6 KB, 0 hits for `send_as_user`) | append `.md` -- works, no code |
| `purl web "<Chinese>"` | junk (adult/dictionary/translate pages) in every Bing variant | do not repair web search |
| find the right doc for a Chinese question | none | **new `llms` recipe: rg over the site's official `llms.txt` index** |
| reason / rank / cite | `/prg ask DIR "q"` | unchanged |

## Measurements

**1. Feishu doc pages are JS-rendered; `<url>.md` is the raw markdown.**
`purl.sh https://open.feishu.cn/document/develop-robots/add-bot-to-external-group` -> 7,661 B html, `send_as_user`
count 0.  Same URL + `.md` -> 20,334 B markdown with the row
`| im:message.send_as_user | 以用户身份发送消息 | 内测中的权限 |`.  11/11 Feishu doc URLs fetched this way
(create, update, list, chat-id, OAuth guide, refresh-token, scope intro, ...).  Already noted in purl SKILL.md
(a0c57398).

**2. Every free general search endpoint failed on Chinese queries** (4 queries x each arm, from helix WSL):

| Arm | Result |
|---|---|
| Bing RSS, `setmkt=en-US` (current recipe) | 3/3 unrelated (pinayreel, xhamster ...), TLS failures |
| Bing RSS, `setmkt=zh-CN` | Baidu Baike/song pages, Bluetooth help, ao3 -- 0 relevant |
| Bing RSS, no market | shallow homepages only (feishu.cn/, /download); `腾讯会议 屏幕共享` -> translate.google.com |
| Bing RSS + `site:open.feishu.cn` | `site:` ignored: dictionary "faint"/"split", investment blogs |
| Bing HTML + `ck/a` base64 decode | Singapore travel blogs, Google login pages |
| Sogou HTML | 1st query 3 relevant hits; every later query 302 -> antispider |
| DuckDuckGo html POST | HTTP 202 anomaly/captcha page, 0 results |
| Baidu, so.com | 0 parsable results |

The Bing RSS title echoes the Chinese query intact, so encoding is not the cause; the free RSS endpoint ranks CJK
badly.  A market switch (`{mkt}` placeholder, tried and reverted) made it worse, not better.

**3. The official sites publish an LLM index -- this works.**
`open.feishu.cn/llms.txt` 200 text/markdown, links 15 section indexes `llms-docs/zh-CN/llms-*.txt`; all 54 linked
index files fetch in 11 s (`parallel -j8`) and carry 3,147 `- [title](url.md): summary` rows.  `rg -F` hits:
`刷新` 14, `user_access_token` 32, `上传文件` 11, `编辑消息` 2 (-> `message/update.md`, the right page),
`预约会议` 2.  The links already end in `.md`, so the fetch step is the measured path 1.  `open.dingtalk.com/llms.txt`
200 (37 links).  WeCom `developer.work.weixin.qq.com/llms.txt` 404.  One miss: the exact phrase `以用户身份发送消息`
is 0 in the index (it lives only in page bodies) -> query by shorter terms, or fetch the hit pages and let prg grep.

## The feature (kiss: one recipe, no new HTTP code)

`recipes/llms.json` + `recipes/llms.sh items`, shaped like `msdocs` / `web`:

- query `SITE TERMS` (e.g. `llms open.feishu.cn "刷新 编辑消息"`); search = curl `https://SITE/llms.txt` and every
  `llms-docs/*.txt` it links (curl `--parallel`), cached in DIR; items = `rg -F` each term over the index lines ->
  the `.md` URLs, deduped, top `-n`.  CJK needs no tokenizer: `rg -F` on the literal term is exact.
- fetch = the item URL as-is (`.md`, `Accept: text/markdown`), ext `md`; then purl's normal `bin2md --corpus`.
- intent: `\bllms\.txt\b`, `\bopen\.(feishu|dingtalk)\.(cn|com)\b`, `飞书|钉钉` + `文档|API`.
- Sites without `llms.txt` (WeCom, Tencent Meeting): rc 1 "no llms.txt" -- the caller passes known URLs instead.
- `web` recipe unchanged; SKILL.md says "Chinese question -> `llms SITE` or a URL, not `web`".

Upgrade only when observed: a site without llms.txt becomes a recurring target (then a per-site recipe like
`msdocs`), or Bing RSS starts ranking CJK (re-run the table above).

Gate (offline, like `test/ask-intent.test.sh`): a fixture `llms.txt` + 2 index files on `python -m http.server`,
query `编辑消息` -> exactly `message/update.md`; query of an absent term -> rc 1.

## Evidence from the run that motivated it

`/workspace/.purl/feishu_docs/` (11 `.md` pages via path 1) -> rg -> the facts committed in chathook 6f615d2
(`10.second.provider/feishu.md` "Key facts": token 2 h / refresh 7 d single-use / re-auth 365 d, edit tenant-only,
events bot-only, cross-tenant 230038).  No web search was needed once the doc URL was known; the llms index is what
finds that URL for a Chinese question.
