Postmortem evidence, meeting 51069d46 (chat 19:meeting_NmE5YjEyMTgtMDA2OC00M2JkLWE5NWItMDk3MTU5NGJiNWE0@thread.v2), collected 2026-11-23T10:42:49Z by chathook postmortem (cluster 179 C).
- chat.raw.jsonl / chat.md    547 chat messages (provider history, all pages, oldest first; deleted ones left out)
- segments.jsonl / transcript.md   331 spoken segments (the meeting worker's ingest, c07)
- notes.jsonl                 353 worker turns + verdicts;  status.json  its counters;  config.json  worker config (passcode redacted)
- SHA256SUMS                  sha256sum -c of every file here (written last)
Not here: the call's own Teams VTT transcript (demo_issues D13 has the recipe).
- events.jsonl                3687 room lines (room chathooks, ts >= the worker's created) -- the orchd event log
- replay-diff.txt             bin/replay-diff.py events.jsonl: effects the live orchd never posted; last line: REPLAY-DIFF effects=435 lost=18 recipe=40
Wrapper: bin/meeting-postmortem.sh (cluster 178 F.21 / 179 C.4) added the two lines above and re-wrote SHA256SUMS.
