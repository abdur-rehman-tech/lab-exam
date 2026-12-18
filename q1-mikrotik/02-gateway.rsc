# STEP 2 - drag this file into Winbox > Files, then run:  /import file-name=02-gateway.rsc
# ether1 = internet/uplink cable.  All other ethernet ports = LAN (laptops).

# 1. Bridge
/interface bridge add name=bridge1 comment="CyberOps LAN"
:foreach i in=[/interface ethernet find where name!="ether1"] do={
  /interface bridge port add bridge=bridge1 interface=[/interface ethernet get $i name]
}

# 2. Gateway IP + DHCP server (pool .10-.50, lease 1800s)
/ip address add address=192.168.88.1/24 interface=bridge1 comment="LAN gateway"
/ip pool add name=lan-pool ranges=192.168.88.10-192.168.88.50
/ip dhcp-server add name=dhcp-lan interface=bridge1 address-pool=lan-pool lease-time=1800s disabled=no
/ip dhcp-server network add address=192.168.88.0/24 gateway=192.168.88.1 dns-server=192.168.88.1 domain=cybercorp.local

# Internet on ether1 (gets its IP from the university / upstream router)
/ip dhcp-client add interface=ether1 use-peer-dns=no add-default-route=yes disabled=no

# 3. DNS forwarding + NAT masquerade
/ip dns set servers=8.8.8.8,8.8.4.4 allow-remote-requests=yes
/ip dns static add name=cybercorp.local address=192.168.88.11 comment="Q2 web server"
/ip firewall nat add chain=srcnat out-interface=ether1 action=masquerade comment="LAN to internet"

# Do not answer DNS queries coming from the WAN side (open resolver protection)
/ip firewall filter add chain=input in-interface=ether1 protocol=udp dst-port=53 action=drop comment="Block WAN DNS"
/ip firewall filter add chain=input in-interface=ether1 protocol=tcp dst-port=53 action=drop comment="Block WAN DNS"

# 4. Port forwarding: router port 8080 -> Member 2 port 80
/ip firewall nat add chain=dstnat dst-address-type=local protocol=tcp dst-port=8080 action=dst-nat to-addresses=192.168.88.11 to-ports=80 comment="8080 to Member2 IIS"
# Hairpin NAT: lets LAN members test http://192.168.88.1:8080 from inside
/ip firewall nat add chain=srcnat src-address=192.168.88.0/24 dst-address=192.168.88.11 protocol=tcp dst-port=80 out-interface=bridge1 action=masquerade comment="Hairpin for LAN test"
