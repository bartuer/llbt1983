docker ps
CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES
root@CPC-bazho-DOABL:/home/bazhou# cd /workspace/
root@CPC-bazho-DOABL:/workspace# cd OfficeAgent/
root@CPC-bazho-DOABL:/workspace/OfficeAgent# cd docker
root@CPC-bazho-DOABL:/workspace/OfficeAgent/docker# ./docker.run.sh 
WARNING: OFFICE_AGENT_LOCAL_API is not set to 'true'. AugLoop will not route to localhost:6010.
  Fix: export OFFICE_AGENT_LOCAL_API=true  (add to your shell profile for persistence)

State already persistent: /agent/logs/ws-capture → /root/.officeagent/ws-capture
State already persistent: /agent → /root/.officeagent/agent-state
State already persistent: /home/jovyan/.claude/projects → /root/.officeagent/claude-projects
officeagent-dev
Mounting OfficeAgent runtime state from /root/.officeagent/agent-state
Mounting Claude SDK project history from /root/.officeagent/claude-projects
L-server hijack enabled: LLM traffic → http://10.18.2.161:11434
WS recording enabled: frames → /root/.officeagent/ws-capture
L-server prompts come from the blanket /workspace mount (/workspace/L-server) — dedicated mount skipped.
CDP host-browser bridge: container dials http://host.docker.internal:9222
  Host prereq: run eval/host/start-edge-cdp.ps1 (+ -ShowRelayHelp for the relay)
Mounting ext4 workspace /workspace → /workspace (source + L-server + siblings)
WARNING: GitHub Copilot config not found at /root/.config/github-copilot
  GHCP SDK auth may not work. Run 'gh auth login' or 'npx @github/copilot-cli auth' on host first.
Mounting GHCP-CLI state from /root/.officeagent/copilot (bind)
Starting container 'officeagent-dev' from image 'officeagent:devlatest'...
c3944b87cd1562b47c76f995117c73cfa45337f16285c88deefece0e7dbc627d
Root shell Copilot CLI: /app/node_modules/@github/copilot-next/node_modules/@github/copilot-linux-x64/copilot

Container started successfully!
  OfficePy service:   http://localhost:5000
  Extension API:      http://localhost:6010
  SSH:                ssh root@localhost -p 2222
  Node.js debugger:   localhost:6020
  L-server (LLM):     http://10.18.2.161:11434
  WS capture (host):  /root/.officeagent/ws-capture
  CDP browser bridge: http://host.docker.internal:9222  (host: eval/host/start-edge-cdp.ps1)
  Probing CDP from inside the container ...
  CDP NOT reachable from container at http://host.docker.internal:9222.
    On the host run:  eval/host/start-edge-cdp.ps1
    (it launches Edge on 9222 AND auto-applies the portproxy relay).
    Re-verify: docker exec officeagent-dev curl -s http://host.docker.internal:9222/json/version

Append this to your Excel Online workbook URL:
  &wdtf=+Microsoft.Office.Excel.TestGate.AugLoopEventServiceDevBypass:true,+Microsoft.Office.Excel.Augloop.EndpointOverride:5,+Microsoft.Office.Excel.FA000000124.AugLoop.AgentInContainer:true
root@CPC-bazho-DOABL:/workspace/OfficeAgent/docker# cd 
root@CPC-bazho-DOABL:~# ls
'"C:\Temp\C2RInstall\disable_updater_payload.ps1"'   NUL				     bashrc_ollama	    local
'C:\OfficeAgent\eval\host\al_start.ps1'		     amd64.arcadia.dev.base.azl3.0.tar.gz    bashrc_patch	    nul
'C:\Temp\C2RInstall\disable_updater_payload.ps1'     amd64.arcadia.emacs30.1_azl3.0.tar.gz   commit_msg.txt
 C:augloop-workflows				     amd64.dev.base.24.04.tar.gz	     devcontainer.exec.sh
 GHCP_SDK_Agent					     amd64.emacs30.1_24.04.tar.gz	     etc
root@CPC-bazho-DOABL:~# ./devcontainer.exec.sh 
root [ /app ]# cd ~/.copilot
cd ~/.copilot
root [ ~/.copilot ]# ls
ls
amd64.arcadia.dev.base.azl3.0.tar.gz   emacs.md5sum              permissions-config.json  session-store.db-wal
amd64.arcadia.dev.rs.azl3.0.tar.gz     etc                       pkg                      settings.json
amd64.arcadia.emacs30.1_azl3.0.tar.gz  ide                       root                     settings.json.bak-1786816652
app                                    installed-plugins         servers                  settings.json.bak.1782469472
bin                                    installed-plugins.lock    session-recovery         settings.json.bak.1786164984
command-history-state.json             lib                       session-state            sidebar-sessions-state
config.json                            logs                      session-store.db         usr
config.json.model-selection.lock       open-sessions-state.json  session-store.db-shm     vscode.session.metadata.cache.json
root [ ~/.copilot ]# tar -zxf amd64.arcadia.dev.base.azl3.0.tar.gz -C /
tar -zxf amd64.arcadia.dev.base.azl3.0.tar.gz -C /
root [ ~/.copilot ]# tar -zxf amd64.arcadia.emacs30.1_azl3.0.tar.gz -C /
tar -zxf amd64.arcadia.emacs30.1_azl3.0.tar.gz -C /
root [ ~/.copilot ]# tar -zxf amd64.arcadia.dev.rs.azl3.0.tar.gz -C /
tar -zxf amd64.arcadia.dev.rs.azl3.0.tar.gz -C /
root [ ~/.copilot ]# /bin/entry &
/bin/entry &
[1] 315
root [ ~/.copilot ]# exit
exit
exit
root@CPC-bazho-DOABL:~# dokcer ps
Command 'dokcer' not found, did you mean:
  command 'docker' from snap docker (29.3.1)
  command 'docker' from deb docker.io (29.1.3-0ubuntu3~24.04.2)
  command 'docker' from deb podman-docker (4.9.3+ds1-1ubuntu0.2)
See 'snap info <snapname>' for additional versions.
root@CPC-bazho-DOABL:~# docker ps
CONTAINER ID   IMAGE                   COMMAND                  CREATED         STATUS         PORTS                                                                                                                                                                            NAMES
c3944b87cd15   officeagent:devlatest   "/officepyapp/entryp…"   2 minutes ago   Up 2 minutes   0.0.0.0:5000->5000/tcp, [::]:5000->5000/tcp, 0.0.0.0:6010->6010/tcp, [::]:6010->6010/tcp, 0.0.0.0:6020->6020/tcp, [::]:6020->6020/tcp, 0.0.0.0:2222->22/tcp, [::]:2222->22/tcp   officeagent-dev
root@CPC-bazho-DOABL:~# cd .ssh 
root@CPC-bazho-DOABL:~/.ssh# docker cp nx.rsa officeagent-dev:/root/.ssh
Successfully copied 1.68kB (transferred 3.58kB) to officeagent-dev:/root/.ssh
root@CPC-bazho-DOABL:~/.ssh# ssh devcontainer