# STEP 3 - keeps Member 1-4 on .10-.13 (Q4 needs these exact IPs). They still get them through DHCP.
# First see the MACs:  /ip dhcp-server lease print
# Replace the 4 MACs below, then paste. On each laptop afterwards: ipconfig /release && ipconfig /renew
/ip dhcp-server lease remove [find]
/ip dhcp-server lease add server=dhcp-lan mac-address=AA:AA:AA:AA:AA:01 address=192.168.88.10 comment="Member1"
/ip dhcp-server lease add server=dhcp-lan mac-address=AA:AA:AA:AA:AA:02 address=192.168.88.11 comment="Member2-IIS"
/ip dhcp-server lease add server=dhcp-lan mac-address=AA:AA:AA:AA:AA:03 address=192.168.88.12 comment="Member3"
/ip dhcp-server lease add server=dhcp-lan mac-address=AA:AA:AA:AA:AA:04 address=192.168.88.13 comment="Member4"
