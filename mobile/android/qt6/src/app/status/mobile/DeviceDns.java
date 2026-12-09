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
            LinkProperties props = cm.getLinkProperties(network);
            if (props == null) return "";
            return pick(props.getDnsServers());
        } catch (RuntimeException e) {
            return "";
        }
    }

    static String pick(List<InetAddress> servers) {
        String fallback = "";
        for (InetAddress address : servers) {
            if (address == null || address.isAnyLocalAddress() || address.isLoopbackAddress()) continue;
            String host = address.getHostAddress();
            if (host == null || host.isEmpty()) continue;
            if (address instanceof Inet4Address) return host;
            if (fallback.isEmpty() && !address.isLinkLocalAddress()) fallback = host;
        }
        return fallback;
    }
}
