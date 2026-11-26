# The three-gateway decision — bridge, collapse, or leave alone

**Status: OPEN.** This is the one decision in plan 01 that a command
cannot settle, and it is deliberately deferred behind item 2.2's
reachability matrix. Plan doc: `.github/REPL/01.devbox.fleet.org.txt`,
item 2.3.

It lives here rather than in the plan because `frontier` owns
unresolved human decisions and rejected alternatives; `org_plan` owns
actionable items. At 123 lines inside the plan it buried the work item
it was attached to.

```org
  - [ ] 2.3 :interrupt: THREE GATEWAYS, ONE FLEET — bridge or collapse?
        The provision note asks it directly: bridge 10.18.0.1 (ea) /
        10.30.0.1 (sea) / 10.26.0.1 (ci), "or we simply delete the one
        in central india and create new one under same project just in
        south east asia?"
        :WHY_THIS_ONE_IS_A_REAL_INTERRUPT and not measurable: deleting
        14 Central India boxes DESTROYS state (irreversible), and
        re-creating them elsewhere may cross a data-residency boundary
        that no command on this box can rule on.  This is the narrow
        case the exec_plan ladder reserves for `ask_user`.
        :what_to_bring_to_that_question — decide 2.2 FIRST, then present:
          (a) VNet peering / Azure Virtual WAN across the 3 gateways —
              keeps all 31 boxes, adds inter-region egress cost;
          (b) collapse Central India into Southeast Asia — 30 of 31 boxes
              in ONE region, simplest network, destroys 14 boxes and
              their local state;
          (c) leave helix alone in East Asia and reach the others purely
              over ssh through whatever 2.2 proves already works —
              zero infra change, and it may already be sufficient.
        :recommend: (c) if 2.2 shows TCP/22 already crosses regions.
        Do nothing expensive until the matrix says it is needed.
        :A_SECOND,_INDEPENDENT_ANALYSIS_REACHED_THE_SAME_SHAPE and it
        is worth weighing because it started from the opposite premise.
        fix.archive/k3s.md set out to build a CLUSTER across these
        gateways and still concluded: do not stretch one control plane
        across East Asia / SE Asia / Central India — "etcd/raft latency
        and packet loss will make the control plane unstable",
        "Control-plane RTT should be very low (single-digit to low tens
        of ms)" — and landed on ONE CLUSTER PER REGION.
        :so_nobody_is_arguing_for_a_single_stretched_system.  Both
        analyses say: keep each region self-sufficient, federate
        loosely.  That is exactly option (c) — helix reaches each
        region over ssh, and no shared quorum spans the WAN.  It also
        REMOVES an argument for option (b): collapsing Central India was
        partly motivated by "one region is simpler", but if the design
        never needs a cross-region quorum, 14 boxes do not have to die
        to get simplicity.
        :so_the_question_to_actually_ask_the_user_narrows — not "bridge
        or collapse?" but "is there a non-technical reason (cost,
        residency, contract) to give up Central India?"  The technical
        case for deleting it is now weak, and that is a measured
        narrowing, not a preference.

        :OPTION_(d)_ADDED_2026-09-07_BY_USER — "we can drop some
        budget, if the purpose to bring all devbox into same network
        gateway to make the orchestrator really fast and stable".
        i.e. SPEND money to consolidate all 31 into ONE gateway, which
        would make a single k3s cluster genuinely viable.
        :THIS_IS_THE_ONE_VERSION_OF_THE_CLUSTER_IDEA_THAT_IS_COHERENT,
        and it deserves a straight answer rather than a restatement of
        the /kiss verdict.  It removes the exact objection k3s.md
        raised — WAN etcd/raft latency — so "fast and stable control
        plane" becomes true.  Cost, measured from inventory.tsv:
        collapsing on Southeast Asia means REBUILDING 15 boxes (14
        centralindia + helix); collapsing elsewhere is worse.
        :BUT_IT_DOES_NOT_BUY_WHAT_IT_IS_BEING_BOUGHT_FOR, and this is
        the part to be honest about.  The thing that limits throughput
        today is NOT network latency and NOT scheduling:
          "What blocks parallel eval is not headlessness — it is a
           SINGLETON. SDX's native chat route reaches Excel through one
           PROCESS-GLOBAL rendezvous (fixed CDP port, one shared
           WebView2 user-data folder, one currentWsSession), so a
           second concurrent leg has nowhere to land."
        A process-global rendezvous is bounded INSIDE one Windows box.
        Moving that box to another gateway does not touch it.  The
        measured ceiling (~6 legs/box; 12 -> 0/12) is a property of
        Excel + WebView2 on that machine, not of the RTT to it.
        :so_the_arithmetic_is: fleet throughput = 31 x ~6, and
        consolidation changes NEITHER factor.  It buys a fast control
        plane for a workload whose bottleneck the control plane never
        touches.
        :WHAT_CONSOLIDATION_*WOULD*_GENUINELY_BUY — so the decision is
        made on the real list, not a strawman:
          - one flat network: no ProxyJump, no per-region ssh config,
            no 3x3 reachability matrix (item 2.2 disappears);
          - Longhorn/shared PVs become practical, which simplifies
            Phase 5 to one answer instead of a per-region choice;
          - one k3s cluster instead of 3 + federation, IF an
            orchestrator is ever wanted later;
          - operationally simpler: one firewall story, one gateway to
            debug.
        Those are real.  They are also all SETUP-SIDE simplifications,
        paid once, and this plan's setup cost is already bounded by the
        pilot in 3.7.
        :recommend_UNCHANGED_but_for_a_sharper_reason: run 2.2 first.
        If ssh already crosses the gateways, consolidation is a
        ~15-box rebuild that buys operational tidiness and zero
        throughput.  Spend the budget only if 2.2 shows the network is
        actually broken, or if something OTHER than eval throughput
        (compliance, a future stateless workload, egress cost) needs
        it.  Do not spend it to make the orchestrator fast, because the
        orchestrator is not what is slow.
        :re-open_this_if_the_singleton_dies — if the eval unit ever
        becomes a stateless container with no Excel and no per-box pin,
        then boxes become fungible, scheduling starts to matter, and
        (d) plus k3s.md is the right design.  That is the same flip
        condition recorded in the /kiss audit; it is one condition, not
        two, and it is about the WORKLOAD, never about the network.

        :"IF_LATENCY_WERE_1ms,_PARALLEL_OVER_HOSTS_x_CORES_IS_POSSIBLE"
        — user, 2026-09-07.  Half right, and the half that is right is
        already free; the half that is not is the ceiling, not the wire.
        :the_free_half — MEASURED: fresh ssh 265 ms/leg vs multiplexed
        20 ms/leg (13x), see item 4.3.  That is handshake cost, removed
        by ControlMaster today, on the network we already have.  No
        budget, no rebuild.
        :the_half_that_1ms_cannot_buy — parallelism per box is capped
        at ~6 concurrent Excel legs by a PROCESS-GLOBAL rendezvous, and
        12 returns 0/12.  `hosts x cores` is the wrong model: a
        16-core box does NOT give 16 legs, because the limit is one
        shared CDP port / WebView2 profile / currentWsSession, not CPU.
        At ~10-20 s per leg, dispatch at 20 ms is ~0.2% of the work —
        so cutting it to 1 ms changes total throughput by ~0.19%.
        :the_honest_scaling_number: 31 boxes x ~6 = ~186 concurrent
        legs, and that number is IDENTICAL at 1 ms and at 200 ms.  The
        way to raise it is to kill the singleton (which
        wwwrootsdx/AddInManager already does on its own path — every
        port, GUID and user-data dir per-instance), not to shorten the
        wire.
        :so_the_two_ideas_belong_to_different_problems — low latency is
        a DISPATCH optimisation and is already 13x won for free;
        per-box concurrency is a WORKLOAD constraint and is where any
        real throughput work has to go.
```
