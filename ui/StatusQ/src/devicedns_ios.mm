#include <QtGlobal>

#include <arpa/inet.h>
#include <netinet/in.h>
#include <resolv.h>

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
    char ipv6[INET6_ADDRSTRLEN] = {};
    for (int i = 0; i < count; ++i) {
        if (servers[i].sin.sin_family == AF_INET && !ipv4[0]) {
            const in_addr_t host = ntohl(servers[i].sin.sin_addr.s_addr);
            if (host == INADDR_ANY || (host >> 24) == IN_LOOPBACKNET)
                continue;
            inet_ntop(AF_INET, &servers[i].sin.sin_addr, ipv4, sizeof(ipv4));
        } else if (servers[i].sin6.sin6_family == AF_INET6 && !ipv6[0]) {
            const in6_addr* addr = &servers[i].sin6.sin6_addr;
            if (IN6_IS_ADDR_LINKLOCAL(addr) || IN6_IS_ADDR_LOOPBACK(addr)
                || IN6_IS_ADDR_UNSPECIFIED(addr))
                continue;
            inet_ntop(AF_INET6, &servers[i].sin6.sin6_addr, ipv6, sizeof(ipv6));
        }
    }
    res_ndestroy(&state);

    const char* chosen = ipv4[0] ? ipv4 : ipv6;
    const int length = static_cast<int>(std::strlen(chosen));
    if (length == 0 || length >= size)
        return 0;

    std::memcpy(buf, chosen, length + 1);
    return length;
}
