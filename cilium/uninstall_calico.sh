#!/bin/bash

# clean calico k8s resources
# Running this on controller node
# Check if jq is installed

# clean calico files
# Runing this on each node
# kubespray 生成的是 calico-kubeconfig，calico manifest 生成的是 calico.kubeconfig
rm -f /etc/cni/net.d/10-calico.conflist /etc/cni/net.d/calico.kubeconfig /etc/cni/net.d/calico-kubeconfig || true
rm -f /opt/cni/bin/calico /opt/cni/bin/calico-ipam || true
iptables-save | grep -iv cali | iptables-restore

# calico 的隧道网卡和路由会残留在 POD CIDR 内（如 x.x.x.x/26 via vxlan.calico、blackhole x.x.x.x/26），
# 如果 cilium 后续给新节点分配了重叠的 podCIDR，会导致该节点的 Pod 不可达，因此需要清理。
# 注意：删除 vxlan.calico 后，尚未接入 cilium 的存量 Pod 的跨节点通信会中断，请随后执行 restartAllPods.sh 或重启主机。
for dev in vxlan.calico vxlan-v6.calico; do
    ip link show "$dev" &>/dev/null && ip link del "$dev"
done
# 删除 vxlan 网卡会连带删除经过它的路由；proto 80 是 calico felix 写入的路由（如 blackhole）
ip -4 route show proto 80 | while read -r route; do ip -4 route del $route; done
ip -6 route show proto 80 | while read -r route; do ip -6 route del $route; done
umount /run/calico/cgroup &>/dev/null || true
rm -rf /var/lib/calico /var/run/calico || true

# 正常来说当 pause 停止后，其 net namespace 也会被删除，节点上的 calico 虚拟网卡也会被回收。但有一些极端条件下，ns 删除并不会导致其内网卡被
# 为了避免这种情况，再次执行手动删除
ip -br a | grep cali | awk -F '@' '{print $1}' | xargs -I {} ip l d {} >/dev/null 2>&1
