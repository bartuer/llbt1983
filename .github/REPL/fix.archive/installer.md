
(link "/workspace/ssg_agent/scripts/start.ps1" 1)

ssg_agent has a clever install method: 

- clone the repo
- leverage already installed docker image
- use ADO git lfs extract bundle directly
- let user to login GHCP

cluster setup a much more complicated 9 repo box cluster, is too heavy
and include bartuer personal information, our plan:

- in MSRADKI ADO project, create a repo name workspace
  then if user git clone in /, a workspace folder structure just like
  this box appear

- how about tserver?
  we refactor it out of cluster and make it a standalone
  service like wserver, lserver, 

  but we lack the tserver which is essential for 
  (link "/workspace/cluster/.github/REPL/106.purl.org.txt" 1)
  cluster is too heavy and include all stuff like room, cserver,
  provision which is not suitable for single box installation

  and we already have tserver.tar.gz in archive

- we submodule all repo we need: 
  not forget configure shadow clone to save space
  - alserver
    (link "/workspace/augloop-workflows/.git/config" 180)
    fork branch ssg_deploy of:
    refs/remotes/origin/dki_research/al_to_arcadia_setup 
  - aserver
    (link "/workspace/OfficeAgent/.git/config" 259)
    fork branch ssg_deploy of:
    refs/remotes/origin/dki_research/*
  - lserver
    (link "/workspace/lserver/.git/config" 235)
    fork branch ssg_deploy of:
    refs/heads/master
  - wserver
    (link "/workspace/wwwrootsdx/.git/config" 170)
    fork branch ssg_deploy of:
    refs/heads/master
  - ssg
    (link "/workspace/ssg_agent/.git/config" 324)
    fork branch ssg_deploy of:
    refs/heads/master
  - tserver
    https://dev.azure.com/MSRADKI/Excel/_git/tserver
    refs/heads/master
  - WV2 bundle

- /workspace/datasets (datasets bundle)
  - only copy j4.28 necessarily needed CopilotDatasets and microcosmo
    files and bundle, just like ssg_agent bundle ssg-sim (not bundle it)

### clone 
  now workspace like cluster have archive bundle above services
  - but to clone the repo into WSL we need token:
  (link "/workspace/cluster/bin/init.sh" 1)
  - the clone will use git-lfs pull create folder, at least 8 bundle
    and create the system bundle suitable for us, most of them we just
    copy the cluster, amd64.arcadia.dev.base.azl3.0.tar.gz need check
    ssh configure and .bashrc, amd64.emacs30.1_26.04.tar.gz.00 also
    has such check

### the ssh (instead of cluster bootstrap)
    (link "/workspace/cluster/bin/box-bootstrap.sh" 1)
    - strip the nx.rsa, but keep the pub key, and host and container
      use machine generate ssh key nam ssg.rsa
    - no ssh relay at all 
      - no sea ip
      - no reverse ssh
    - pretty simple configure
      only between host and container
    - should have emacs

### check and service up (instead of cluster service and harness provision)
  - most heavy part is built AL and OA image
    the container is full feature container like our ctx, just no
    whole 
  - AL can bundle binary
  - OA need build the image
  - WV2 and Excel follow the cluster provision
  - start lserver, wserver, tserver, aserver
  - pass bench readiness check

### smoke
- so we should link the ~/.copilot/skills to
    workspace/ssg_agent/.github/skills
    - our main prg will be there, but we need replace the ssg_agent prg
    with cluster prg
    - and skill ssg also global available
- ~/.fleet
  - no ip
  - no network
  - only service-debug
- test on totally new machine
  need figure out how to test the service up (because we are on
  already have service running machine) on dev machine
  I will find new machine to test
  
the final goal is make our bench can launch by /ssh bench in popup
GHCP CLI, and user just use the Excel kiss pane to try prg ask +
ctxcore and also try via AL relayed Excel Copilot, it is almost same
box provisioned like us, but without the ssh mesh based cluster, no
room, no cli tools, but prg, ssg is same, askbench-eval folder still
works, but without repo

after we create the repo, /org_plan
/workspace/workspace/.github/REPL/01.provision.org.txt, and setup kind
of isolated chroot, maybe try the bundle tar in a container? think
carefully with /kiss and /frontier then /exec_plan 01 in core