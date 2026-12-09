#include <QtGlobal>

#include <arpa/inet.h>
#include <net/if.h>
#include <netinet/in.h>
#include <resolv.h>

#include <cstdio>
#include <cstring>

extern "C" Q_DECL_EXPORT int statusq_deviceDnsServer(char* buf, int size)
{
    if (!buf || size <= 0)
        return 0;
    buf[0] = '\0';

    struct __res_state state;
    std::memset(&state, 0, sizeof(state));
    if (res_ninit(&state) != 0)
        return 0;

    union res_sockaddr_union servers[MAXNS];
    const int count = res_getservers(&state, servers, MAXNS);

    char ipv4[INET_ADDRSTRLEN] = {};
    char global6[INET6_ADDRSTRLEN] = {};
    char linkLocal6[INET6_ADDRSTRLEN + IF_NAMESIZE + 1] = {};
    for (int i = 0; i < count; ++i) {
        if (servers[i].sin.sin_family == AF_INET && !ipv4[0]) {
            const in_addr_t host = ntohl(servers[i].sin.sin_addr.s_addr);
            if (host == INADDR_ANY || (host >> 24) == IN_LOOPBACKNET)
                continue;
            inet_ntop(AF_INET, &servers[i].sin.sin_addr, ipv4, sizeof(ipv4));
        } else if (servers[i].sin6.sin6_family == AF_INET6) {
            in6_addr addr = servers[i].sin6.sin6_addr;
            if (IN6_IS_ADDR_LOOPBACK(&addr) || IN6_IS_ADDR_UNSPECIFIED(&addr))
                continue;
            if (!IN6_IS_ADDR_LINKLOCAL(&addr)) {
                if (!global6[0])
                    inet_ntop(AF_INET6, &addr, global6, sizeof(global6));
                continue;
            }
            if (linkLocal6[0])
                continue;
            // The kernel may keep the scope in bytes 2-3 of a link-local address.
            uint32_t scope = servers[i].sin6.sin6_scope_id;
            if (scope == 0)
                scope = (uint32_t(addr.s6_addr[2]) << 8) | addr.s6_addr[3];
            addr.s6_addr[2] = 0;
            addr.s6_addr[3] = 0;
            char ifname[IF_NAMESIZE] = {};
            if (scope == 0 || !if_indextoname(scope, ifname))
                continue;
            char host[INET6_ADDRSTRLEN] = {};
            inet_ntop(AF_INET6, &addr, host, sizeof(host));
            std::snprintf(linkLocal6, sizeof(linkLocal6), "%s%%%s", host, ifname);
        }
    }
    res_ndestroy(&state);

    const char* chosen = ipv4[0] ? ipv4 : (global6[0] ? global6 : linkLocal6);
    const int length = static_cast<int>(std::strlen(chosen));
    if (length == 0 || length >= size)
        return 0;

    std::memcpy(buf, chosen, length + 1);
    return length;
}
