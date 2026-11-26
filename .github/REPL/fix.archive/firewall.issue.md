    `python3 -m http.server 11436 --bind 0.0.0.0` (LISTEN confirmed):
    c01 -> c00:11436 = `000` after 5s.  CONTROL: c00's own 11434/11435
    also LISTEN 0.0.0.0 and are also closed from c01, while :2200 is open.
    The Windows firewall passes only the mesh ssh ports; see plan 32
    (link ".github/REPL/32.fleet.firewall.org.txt" 1), "11434 rules=0".

lserver and wserver are shared resource so the 11434 and 47390 should
be visible by all box in the same island


/org_plan update 
(link "/workspace/cluster/.github/REPL/32.fleet.firewall.org.txt" 1)

to make the 2 port at least pass the wsl firewall, and fan out the
firewall update by box-bootstrap.sh on 31 box