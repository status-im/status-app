package app.status.mobile;

import android.content.Context;
import android.net.ConnectivityManager;
import android.net.LinkProperties;
import android.net.Network;

import java.net.Inet4Address;
import java.net.InetAddress;
import java.util.List;

public final class DeviceDns {
    private DeviceDns() {}

    /** First DNS server of the active network, IPv4 preferred; empty when there is none. */
    public static String firstServer(Context context) {
        try {
            ConnectivityManager cm =
                (ConnectivityManager) context.getSystemService(Context.CONNECTIVITY_SERVICE);
            if (cm == null) return "";
            Network network = cm.getActiveNetwork();
            if (network == null) return "";
            return firstServer(cm.getLinkProperties(network));
        } catch (RuntimeException e) {
            return "";
        }
    }

    /** First DNS server of a network, IPv4 preferred; empty when there is none. */
    public static String firstServer(LinkProperties props) {
        if (props == null) return "";
        return pick(props.getDnsServers(), props.getInterfaceName());
    }

    /** IPv4 first, then global IPv6, then link-local IPv6 with its interface as the zone. */
    static String pick(List<InetAddress> servers, String interfaceName) {
        String global6 = "";
        String linkLocal6 = "";
        for (InetAddress address : servers) {
            if (address == null || address.isAnyLocalAddress() || address.isLoopbackAddress()) continue;
            String host = address.getHostAddress();
            if (host == null || host.isEmpty()) continue;
            if (address instanceof Inet4Address) return host;
            int zone = host.indexOf('%');
            if (address.isLinkLocalAddress()) {
                if (linkLocal6.isEmpty() && interfaceName != null && !interfaceName.isEmpty()) {
                    linkLocal6 = (zone >= 0 ? host.substring(0, zone) : host) + "%" + interfaceName;
                }
            } else if (global6.isEmpty()) {
                global6 = zone >= 0 ? host.substring(0, zone) : host;
            }
        }
        return global6.isEmpty() ? linkLocal6 : global6;
    }
}
