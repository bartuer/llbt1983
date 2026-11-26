### What we have

- /workspace/bin2md : the context core tool

- tallwc: 5 WSL layer services, tserver, alserver, lserver, wserver, cserver (link "~/.fleet/fleet-service.json" 1)

- the cluster: (link "~/.fleet/fleet-ips.json" 6749) 
  - the room: agentic orchestrator (link "/workspace/cluster/.github/REPL/fix.archive/plan-task-tree.md" 1)
    (link "/workspace/cluster/bin/cserver.py" 1)
    (link "/workspace/cluster/bin/room-dispatch.py" 1)
  - the maintain facility: (link "/workspace/cluster/bin/svc-reconcile.py" 24)
  - the control console: (link "/workspace/cluster/bin/cli-sessions.sh" 1)
    - cli --version
  
- ssg: the fast dev loop
  (link "/workspace/OfficeAgent/agents/ssg-agent/Readme.md" 1)
  - TODO we need integrate with wserver
    -> plan (link "/workspace/ssg_agent/.github/REPL/265.ssg.bench.wserver.org.txt" 1)  [research done; open :interrupt: C.0 D.0]
  - TODO we need follow evn+CopilotDatasets format
    -> plan (link "/workspace/ssg_agent/.github/REPL/266.evn.grade.format.org.txt" 1)  [DONE 1-2, 3.1/3.4 @7bca6d4; 3.2 oracle HITL, 3.3 E2E open]
  - TODO pick up the method of ghcp_call_evn, but NOT copy
    -> plan (link "/workspace/ssg_agent/.github/REPL/266.evn.grade.format.org.txt" 1) (link "/workspace/ssg_agent/.github/REPL/268.headless.eval.org.txt" 1)  [grader re-derived from prepare-grading.cjs, not copied]

- OfficeAgent: (aserver in container)
  - TODO we will integerate prg and bin2md here
    -> plan (link "/workspace/ssg_agent/.github/REPL/267.prg.bin2md.officeagent.org.txt" 1)  [research done; open :interrupt: D.2]
    - maybe start by a fast loop ssg-sim method?
  - (link "/workspace/OfficeAgent/scripts/dev-loop.sh" 1)
  - branch: merge/main-v26c92c0-sync -> dki_research/excel_agent_ghcp_container

- Al: /workspace/augloop-workflows
  - branch :  dki_research/al_wsl_build
  - it provide the relay path for headless like GHCP call mcp ghcp_call_evn
  
- dataset: 
  - microcosmo: (link "/workspace/datasets/microcosmo/crossapp-cases-1224/README.md" 1)
  
- eval grader:
  - how to reference the eval set and call evn grader:
    (link "/workspace/ghcp_call_evn/.github/skills/eval-cli-copilotdatasets/scripts/prepare-grading.cjs" 12370)
  - evn eval artifacts downloader:
    (link "/workspace/ebr/bid.py" 1)

- eval case:
  (link "/workspace/datasets/CopilotDatasets/README.md" 1)
  
### Goal: demo accuracy/performance prg + bin2md on e2e Excel Arcadia

#### workflow bring the context core: bin2md
- input : a folder suitable for bin2md handle
- query : build eval utterance ask the question about the folder artifacts 
- wserver -> aserver
- bin2md : parse artifacts -> token stream + cell stream -> schema discover + type inference -> SQLite 
- prg: use the power of one line mini language search tools:
  - rg
  - jq
  - parallel
  - bin2md
  - sql
- officejs generate from the cell query and caculate result and send back to officejs runtime run in Excel App
  - wserver headful
  - officejs rumtime 
- workbook update

#### dev loop
- TODO prepare dataset
  -> plan (link "/workspace/ssg_agent/.github/REPL/266.evn.grade.format.org.txt" 1) (link "/workspace/ssg_agent/.github/REPL/269.regression.200.org.txt" 1)  [format DONE via /ssg import; regression set = 269]
  - with artifacts format follow CopilotDatasets
  - include regression eval 
- bench via ssg use wserver (mcp)
  /ssg bench
  - TODO grade by al.evn grade system like ghcp_call_evn
    -> plan (link "/workspace/ssg_agent/.github/REPL/266.evn.grade.format.org.txt" 1)  [LLM-free grade_evn.py + cheap judge DONE]
- find improvement/issue on telemetry and grade 
  /ssg debug invoke prg
- TODO /ssg report
  -> plan (link "/workspace/ssg_agent/.github/REPL/270.ssg.report.publish.org.txt" 1)  [research done; open :interrupt: 2.0]
  - jupyter notebook show key stat on all information
- TODO /ssg publish
  -> plan (link "/workspace/ssg_agent/.github/REPL/270.ssg.report.publish.org.txt" 1)  [gated on :interrupt: 2.0 evn target]
  - upload the eval to evn platform 
  
### How to achieve the Goal: session swarm
we will slowly fill up whole cluster with our sessions:

- use org_plan with /kiss and /frontier on all TODO or lack, need modify parts in cluster
- setup the repair room
    -> (link "/workspace/cluster/.github/REPL/65.session.swarm.org.txt" 1) Phase R [DONE @0c7acba]
  - OfficeAgent should merge the verified branch
      -> PARKED: hitl 20261001T073831Z-78b65d (re-raised repair 20261001T183415Z-70e2e4)
  - augloop-workflows should own the alserver start
      -> (link "/workspace/cluster/.github/REPL/64.alserver.to.augloop.org.txt" 1)
  - tallwc and ssh repair/reboot on the fly autonmously
- setup the loop room
    -> room swarm_loop LIVE: monitor c02, coder cj05, bencher c16; plan 266 ROOT final.
       Next pick blocked: every 265..270 has an open :interrupt: (hitl 20261001T192727Z-0f4296)
  - planner/monitor
    - research
      - the dependency
      - we lack lots of shim to connect so many repo
        - clean
        - decouple
        - smooth
    - split the task cross repo
      - each TODO in this file could be a big plan run in community
    - design plan with-in mind as minimal/necessary HITL
    - carefully design and track the plan
    - push exec_plan
    - check the progress
  - coder
    - component/repo
      - all repo mentioned here can be modify
      - binary compile/deploy
      - service restart in tmux
    - WI
      - implement
      - bug fix
    - audit
      - code review
  - bencher
    - TODO support eval by headless path?
      -> plan (link "/workspace/ssg_agent/.github/REPL/268.headless.eval.org.txt" 1)  [open :interrupt: A.4 agent+executor pick]
      - like ghcp_call_evn
      - copilot call the mcp
        - headless path like oagent support
        - TODO wserver support headless path?
          -> plan (link "/workspace/ssg_agent/.github/REPL/268.headless.eval.org.txt" 1)  [MEASURED: wserver has NO headless path]
    - organise bench running
      - via /ssg bench -> wserver
      - parallel
        - Excel
        - ALS ws session
        - leverage the whole cluster resource
      - grading 
        - align with evn
        - LLM free
        - use cheap model
          - mai
          - gpt-5.4
    - fire bug by post issue to room
      - request new feature
        - like speed up grading by 
      - planner will take the system design problem
      - coder will take the fixing task
    - TODO the regression eval
      -> plan (link "/workspace/ssg_agent/.github/REPL/269.regression.200.org.txt" 1)  [205 cases; open :interrupt: 1.0 3.0]
      - find out the 200 case
        - finbench
        - customerbench
      - use the grader not our cross artifacts grader
      - not in the loop
        - major version bump need such verify
        - it is a test run regression bench local on upload it to EVN platform
          - first download artifacts by 
