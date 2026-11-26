now we have many parallel exploration and improvement task:

### 1. pickup challenge case from EVN bench and begin hill climb
    - plan:
        - "/workspace/datasets/EAEval_Codebase/.github/REPL/01.trajectory.code.mining.org.txt"
        - "/workspace/datasets/EAEval_Codebase/.github/REPL/02.pickup.challenge.case.from.3.bench.org.txt"
        - "/workspace/bin2md/.github/REPL/14.block.split+period.tokens.org.txt"
        - "/workspace/cluster/.github/REPL/118.hc3b.ask.ctxcore.climb.org.txt"
          
### 2. mining bencmark evalset from code cluster space
    this work should generate superset of group 1, so they need merge
    the case and update the bin2md, cluster plan
    - room: candidate
    - plan:
        - "/workspace/datasets/EAEval_Codebase/.github/REPL/03.ask.feasible.set.org.txt"
        - "/workspace/cluster/.github/REPL/121.af03.ask.candidate.climb.org.txt"

### 3. wide table improvement
    - room: core
    - plan:
        - "/workspace/bin2md/.github/REPL/15.wide.spec.query.fix.org.txt"
           seems stuck by bin2md regression?

### 4. aug-7 hill climb 
    holdout 12 goal achieved, aug-7 struggle
    - room: topic
    - plan:
        - "/workspace/bin2md/.github/REPL/12.clean.fix+clean.spec.org.txt"
        - "/workspace/cluster/.github/REPL/117.spec.hill.climb.org.txt"

### 5. gradder align with CD/AL genetic rubric but model free -> new bench
    - room: core
    - plan:
        - "/workspace/cluster/.github/REPL/109.adopt.agentic.rubric.org.txt"
        - "/workspace/cluster/.github/REPL/110.h30c.agentic.rubric.hc.org.txt"
        - "/workspace/cluster/.github/REPL/111.h110.34.case.review.org.txt"
        - "/workspace/cluster/.github/REPL/112.h20.split.semantic.join.org.txt"

### 6. new bench and hill climb
    - room: core
    - plan:
        - "/workspace/cluster/.github/REPL/113.wasting.fix.org.txt"
        - "/workspace/cluster/.github/REPL/114.semantic_join.type_inference.augment.h20.org.txt"
        - "/workspace/cluster/.github/REPL/115.data.clean.spec.fast,sql.design.org.txt"
        - "/workspace/bin2md/.github/REPL/12.clean.fix+clean.spec.org.txt"
        - "/workspace/cluster/.github/REPL/116.composite.key.fanout.guard.org.txt"
          totally not begin, why?
        
### 7. audit and review
    - room: audit
    - plan:
        - "/workspace/cluster/.github/REPL/119.spec.ask.query.audit.org.txt"

### 8. killer scenario: multi turn benefit from 
    - room: core
    - plan:
        - "/workspace/cluster/.github/REPL/120.keep.prg.cache.org.txt"

### 9. deploy
    - room: topic
    - plan:
      root@CPC-bazho-859WW:/workspace/workspace/.github/REPL/05.standalone.install.fix.org.txt
      (c17wsl)
      
      
in last week we have a long journey 
- from 5,6 as init wave
- then 3,4 as on going second wave
- the wave like 
  - we review the bench, 
  - audit and fix the case, 
  - on new bench begin hill climb
    - ask
    - bin2md
  - begin mining new bench
- now we reach 1,2 wave
- meanwhile we also keep eye on:
  - deliver 9
  - experience 8
  - review 7
  
  they are cross repo, cross box, cross plan and cross room, I ask
  /org_plan 122,wave.3.org.txt to very well manage those activities: 
  
  - mark machine out of bench fleet, like c17 for test bundle install
  - keep run /fleet_ssh bench readiness check to prepare plenty
    machine for bench
  - read through those 21 org plans to make the take suitable for
    exec_plan in room (most of them actually autonomously exec in
    room)
    
  our goal is clear: to make ask+ctxcore shining in killer scenario,
  and for EVN bench onx beat offp, and we can demo that in 1 20min
  finish install full feature local running bundle
  