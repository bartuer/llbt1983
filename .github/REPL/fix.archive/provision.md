### devbox list:
(link "/workspace/research/cluster/.github/REPL/fix.archive/bdc18a07-dd60-4071-86c0-48b109e7e506.jsonl" 922825)

### devcenter REST API based python/ts solution for provision/manage

### provision on Windows:

- WSL
  - service ssh start
- Docker

  (link "/workspace/OfficeAgent/eval/host/install/README.md" 1)
- Wv2
- Excel

- source 
  ADO auth for NPM and PIP
  
- GHCP CLI in WSL and ghe sign in

it should be single provision file setup every thing (link
"/workspace/OfficeAgent/agents/ssg-agent/scripts/start.ps1" 1) make it
ready to dev like ssh host Windows machine

### research network solution
    how to make 3 gateway pingable each other?
    10.18.0.1 (east asia) 10.30.0.1 (south east asia) and 10.26.0.1
    (central india)
    
    /frontier Azure resource to bridge the 3 gateway?
    
    or we simply delete the one in central india and create new one
    under same project just in south east asia?
    
    the whole
### research universal FS
    - in same region we create NFS inside the azure network which
      10.30.0.1 live, and mount it for all WSL and docker container to
      share data like report
      
    - Ext4 in WSL and mount into the container as local fs pretty fast
    
    - /kiss HDFS? 
    