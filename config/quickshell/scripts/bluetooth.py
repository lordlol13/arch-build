#!/usr/bin/env python3
import json
import os
import re
import signal
import subprocess
import sys

PID_FILE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "quickshell_bt_scan.pid")

try:
    import gi
    gi.require_version("Gio", "2.0")
    gi.require_version("GLib", "2.0")
    from gi.repository import Gio, GLib
    HAS_GI = True
except Exception:
    HAS_GI = False


def run_cmd(cmd, timeout=8, input_text=None):
    try:
        res = subprocess.run(
            cmd,
            input=input_text,
            capture_output=True,
            text=True,
            timeout=timeout,
        )
        return res.returncode, res.stdout, res.stderr
    except subprocess.TimeoutExpired:
        return -1, "", "Timeout"
    except Exception as e:
        return -1, "", str(e)


def get_device_icon(name, icon_type=""):
    lower_name = (name or "").lower()
    lower_icon = (icon_type or "").lower()
    if "airpod" in lower_name:
        return "󰥰"
    if any(
        k in lower_name
        for k in [
            "headphone",
            "headset",
            "buds",
            "earphone",
            "wh-1000",
            "wf-1000",
            "soundcore",
            "freebuds",
            "galaxy buds",
        ]
    ) or any(k in lower_icon for k in ["headset", "audio"]):
        return "󰋋"
    if "speaker" in lower_name or "soundbar" in lower_name:
        return "󰓃"
    if "mouse" in lower_name or "mouse" in lower_icon:
        return "󰍽"
    if "keyboard" in lower_name or "keyboard" in lower_icon:
        return "󰌌"
    if (
        any(k in lower_name for k in ["iphone", "pixel", "galaxy", "phone", "xiaomi", "redmi"])
        or "phone" in lower_icon
    ):
        return "󰏲"
    if any(k in lower_name for k in ["watch", "band", "vibe", "fit"]) or "watch" in lower_icon:
        return "󱌱"
    if any(k in lower_name for k in ["controller", "gamepad", "xbox", "dualsense", "dualshock"]):
        return "󰊴"
    return "󰂯"


def _get_managed_objects():
    if not HAS_GI:
        return None
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        res = bus.call_sync(
            "org.bluez",
            "/",
            "org.freedesktop.DBus.ObjectManager",
            "GetManagedObjects",
            None,
            GLib.VariantType("(a{oa{sa{sv}}})"),
            Gio.DBusCallFlags.NONE,
            3000,
            None,
        )
        return bus, res.unpack()[0]
    except Exception:
        return None


def _find_adapter_and_device(objects, mac=None):
    adapter_path = None
    adapter_props = {}
    device_path = None
    device_props = {}
    target_mac = mac.upper() if mac else None

    for path, ifaces in objects.items():
        if "org.bluez.Adapter1" in ifaces and adapter_path is None:
            adapter_path = path
            adapter_props = ifaces["org.bluez.Adapter1"]
        if target_mac and "org.bluez.Device1" in ifaces:
            dprops = ifaces["org.bluez.Device1"]
            if str(dprops.get("Address", "")).upper() == target_mac:
                device_path = path
                device_props = dprops

    return adapter_path, adapter_props, device_path, device_props


def _dbus_set_prop(bus, obj_path, iface, prop, variant):
    bus.call_sync(
        "org.bluez",
        obj_path,
        "org.freedesktop.DBus.Properties",
        "Set",
        GLib.Variant("(ssv)", (iface, prop, variant)),
        None,
        Gio.DBusCallFlags.NONE,
        3000,
        None,
    )


def _dbus_call(bus, obj_path, iface, method, params=None, timeout_ms=10000):
    bus.call_sync(
        "org.bluez",
        obj_path,
        iface,
        method,
        params,
        None,
        Gio.DBusCallFlags.NONE,
        timeout_ms,
        None,
    )


def _empty_status(available=True):
    return {
        "available": available,
        "powered": False,
        "discovering": False,
        "connected": False,
        "connected_count": 0,
        "primary_name": "",
        "primary_battery": -1,
        "primary_icon": "󰂲",
        "connected_devices": [],
        "paired_devices": [],
        "discovered_devices": [],
    }


def _get_status_dbus():
    managed = _get_managed_objects()
    if managed is None:
        return None
    _, objects = managed
    adapter_path, adapter_props, _, _ = _find_adapter_and_device(objects)
    if not adapter_path:
        return _empty_status(available=False)

    powered = bool(adapter_props.get("Powered", False))
    discovering = bool(adapter_props.get("Discovering", False))
    if not powered:
        return _empty_status(available=True)

    connected_devices = []
    paired_devices = []
    discovered_devices = []

    for path, ifaces in objects.items():
        dev = ifaces.get("org.bluez.Device1")
        if not dev:
            continue
        if not path.startswith(adapter_path + "/"):
            continue
        mac = str(dev.get("Address", "")).strip()
        if not mac:
            continue

        name = str(dev.get("Name") or mac)
        alias = str(dev.get("Alias") or name or mac)
        paired = bool(dev.get("Paired", False))
        trusted = bool(dev.get("Trusted", False))
        connected = bool(dev.get("Connected", False))
        icon_type = str(dev.get("Icon", ""))

        battery = -1
        bat_iface = ifaces.get("org.bluez.Battery1")
        if bat_iface and "Percentage" in bat_iface:
            try:
                battery = int(bat_iface["Percentage"])
            except (TypeError, ValueError):
                battery = -1

        disp_name = alias or name or mac
        is_airpods = "airpod" in disp_name.lower()
        is_raw_mac = bool(re.match(r"^[0-9A-Fa-f]{2}[-:][0-9A-Fa-f]{2}", disp_name))

        entry = {
            "mac": mac,
            "name": name,
            "alias": alias,
            "paired": paired,
            "trusted": trusted,
            "connected": connected,
            "battery": battery,
            "icon": get_device_icon(disp_name, icon_type),
            "icon_type": icon_type,
            "is_airpods": is_airpods,
            "is_raw_mac": is_raw_mac,
        }

        if connected:
            connected_devices.append(entry)
        elif paired:
            paired_devices.append(entry)
        else:
            discovered_devices.append(entry)

    discovered_devices.sort(
        key=lambda d: (
            0 if d["is_airpods"] else (1 if not d.get("is_raw_mac") else 2),
            (d["alias"] or d["name"]).lower(),
        )
    )
    discovered_devices = discovered_devices[:25]

    primary_name = ""
    primary_battery = -1
    primary_icon = "󰂯"
    if connected_devices:
        p = connected_devices[0]
        primary_name = p["alias"] or p["name"]
        primary_battery = p["battery"]
        primary_icon = p["icon"]

    return {
        "available": True,
        "powered": powered,
        "discovering": discovering,
        "connected": len(connected_devices) > 0,
        "connected_count": len(connected_devices),
        "primary_name": primary_name,
        "primary_battery": primary_battery,
        "primary_icon": primary_icon,
        "connected_devices": connected_devices,
        "paired_devices": paired_devices,
        "discovered_devices": discovered_devices,
    }


def _get_device_info_cli(mac):
    rc, stdout, _ = run_cmd(["bluetoothctl", "info", mac], timeout=3)
    info = {
        "mac": mac,
        "name": mac,
        "alias": mac,
        "paired": False,
        "trusted": False,
        "connected": False,
        "battery": -1,
        "icon": "󰂯",
        "icon_type": "",
        "is_airpods": False,
        "is_raw_mac": False,
    }
    if rc != 0:
        return info

    for line in stdout.splitlines():
        line = line.strip()
        if line.startswith("Name:"):
            info["name"] = line[5:].strip()
        elif line.startswith("Alias:"):
            info["alias"] = line[6:].strip()
        elif line.startswith("Paired:"):
            info["paired"] = "yes" in line
        elif line.startswith("Trusted:"):
            info["trusted"] = "yes" in line
        elif line.startswith("Connected:"):
            info["connected"] = "yes" in line
        elif line.startswith("Icon:"):
            info["icon_type"] = line[5:].strip()
        elif "Battery Percentage:" in line:
            m = (
                re.search(r"\((\d+)\)", line)
                or re.search(r"(\d+)%", line)
                or re.search(r"Battery Percentage:.*?(\d+)", line)
            )
            if m:
                try:
                    info["battery"] = int(m.group(1))
                except ValueError:
                    pass

    disp_name = info["alias"] or info["name"] or mac
    info["is_airpods"] = "airpod" in disp_name.lower()
    info["is_raw_mac"] = bool(re.match(r"^[0-9A-Fa-f]{2}[-:][0-9A-Fa-f]{2}", disp_name))
    info["icon"] = get_device_icon(disp_name, info["icon_type"])
    return info


def _get_status_cli():
    rc, show_out, _ = run_cmd(["bluetoothctl", "show"], timeout=3)
    if rc != 0:
        return _empty_status(available=False)

    powered = "Powered: yes" in show_out
    discovering = "Discovering: yes" in show_out
    if not powered:
        return _empty_status(available=True)

    _, conn_out, _ = run_cmd(["bluetoothctl", "devices", "Connected"], timeout=3)
    connected_macs = set()
    connected_devices = []
    for line in conn_out.splitlines():
        parts = line.strip().split(" ", 2)
        if len(parts) >= 3 and parts[0] == "Device":
            mac = parts[1]
            connected_macs.add(mac)
            dev = _get_device_info_cli(mac)
            dev["connected"] = True
            connected_devices.append(dev)

    _, paired_out, _ = run_cmd(["bluetoothctl", "devices", "Paired"], timeout=3)
    paired_macs = set()
    paired_devices = []
    for line in paired_out.splitlines():
        parts = line.strip().split(" ", 2)
        if len(parts) >= 3 and parts[0] == "Device":
            mac = parts[1]
            paired_macs.add(mac)
            if mac not in connected_macs:
                dev = _get_device_info_cli(mac)
                dev["connected"] = False
                paired_devices.append(dev)

    _, all_out, _ = run_cmd(["bluetoothctl", "devices"], timeout=3)
    discovered_devices = []
    for line in all_out.splitlines():
        parts = line.strip().split(" ", 2)
        if len(parts) >= 3 and parts[0] == "Device":
            mac = parts[1]
            name = parts[2].strip()
            if mac in connected_macs or mac in paired_macs:
                continue
            is_raw_mac = bool(re.match(r"^[0-9A-Fa-f]{2}[-:][0-9A-Fa-f]{2}", name))
            is_airpod = "airpod" in name.lower()
            discovered_devices.append(
                {
                    "mac": mac,
                    "name": name,
                    "alias": name,
                    "paired": False,
                    "connected": False,
                    "trusted": False,
                    "battery": -1,
                    "icon": get_device_icon(name),
                    "icon_type": "",
                    "is_airpods": is_airpod,
                    "is_raw_mac": is_raw_mac,
                }
            )

    discovered_devices.sort(
        key=lambda d: (
            0 if d["is_airpods"] else (1 if not d.get("is_raw_mac") else 2),
            d["name"].lower(),
        )
    )
    discovered_devices = discovered_devices[:25]

    primary_name = ""
    primary_battery = -1
    primary_icon = "󰂯"
    if connected_devices:
        p = connected_devices[0]
        primary_name = p["alias"] or p["name"]
        primary_battery = p["battery"]
        primary_icon = p["icon"]

    return {
        "available": True,
        "powered": powered,
        "discovering": discovering,
        "connected": len(connected_devices) > 0,
        "connected_count": len(connected_devices),
        "primary_name": primary_name,
        "primary_battery": primary_battery,
        "primary_icon": primary_icon,
        "connected_devices": connected_devices,
        "paired_devices": paired_devices,
        "discovered_devices": discovered_devices,
    }


def get_status():
    res = _get_status_dbus()
    if res is not None:
        return res
    return _get_status_cli()


def set_power(enable):
    managed = _get_managed_objects()
    if managed is not None:
        bus, objects = managed
        adapter_path, _, _, _ = _find_adapter_and_device(objects)
        if adapter_path:
            try:
                _dbus_set_prop(bus, adapter_path, "org.bluez.Adapter1", "Powered", GLib.Variant("b", enable))
                if enable:
                    _dbus_set_prop(bus, adapter_path, "org.bluez.Adapter1", "Pairable", GLib.Variant("b", True))
                return {"powered": enable}
            except Exception:
                pass
    if enable:
        run_cmd(["bluetoothctl", "power", "on"], timeout=5)
        run_cmd(["bluetoothctl", "pairable", "on"], timeout=3)
    else:
        run_cmd(["bluetoothctl", "power", "off"], timeout=5)
    return {"powered": enable}


def toggle_power():
    managed = _get_managed_objects()
    if managed is not None:
        bus, objects = managed
        adapter_path, adapter_props, _, _ = _find_adapter_and_device(objects)
        if adapter_path:
            currently_on = bool(adapter_props.get("Powered", False))
            return set_power(not currently_on)
    _, show_out, _ = run_cmd(["bluetoothctl", "show"], timeout=3)
    return set_power("Powered: yes" not in show_out)


def scan_start(duration=20):
    scan_stop()
    proc = subprocess.Popen(
        ["bluetoothctl", "--timeout", str(duration), "scan", "on"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    with open(PID_FILE, "w", encoding="utf-8") as f:
        f.write(str(proc.pid))
    return {"status": "scanning", "pid": proc.pid}


def scan_stop():
    if os.path.exists(PID_FILE):
        try:
            with open(PID_FILE, "r", encoding="utf-8") as f:
                pid = int(f.read().strip())
            comm_path = f"/proc/{pid}/comm"
            if os.path.exists(comm_path):
                with open(comm_path, "r", encoding="utf-8") as cf:
                    if cf.read().strip() == "bluetoothctl":
                        os.kill(pid, signal.SIGTERM)
        except Exception:
            pass
        try:
            os.remove(PID_FILE)
        except Exception:
            pass

    managed = _get_managed_objects()
    if managed is not None:
        bus, objects = managed
        adapter_path, adapter_props, _, _ = _find_adapter_and_device(objects)
        if adapter_path:
            if adapter_props.get("Discovering", False):
                try:
                    _dbus_call(bus, adapter_path, "org.bluez.Adapter1", "StopDiscovery", None, 4000)
                except Exception:
                    pass
            return {"status": "stopped"}

    run_cmd(["bluetoothctl", "scan", "off"], timeout=4)
    return {"status": "stopped"}


def pair_device(mac):
    script = "\n".join(
        [
            "power on",
            "pairable on",
            "agent NoInputNoOutput",
            "default-agent",
            f"trust {mac}",
            f"pair {mac}",
            f"connect {mac}",
            "quit",
            "",
        ]
    )
    rc, out, err = run_cmd(["bluetoothctl"], timeout=25, input_text=script)
    combined = (out or "") + (err or "")
    success = (
        "Connection successful" in combined
        or "Pairing successful" in combined
        or (rc == 0 and "Failed" not in combined)
    )
    return {"success": success, "output": combined}


def connect_device(mac):
    managed = _get_managed_objects()
    if managed is not None:
        bus, objects = managed
        _, _, device_path, _ = _find_adapter_and_device(objects, mac)
        if device_path:
            try:
                _dbus_set_prop(bus, device_path, "org.bluez.Device1", "Trusted", GLib.Variant("b", True))
                _dbus_call(bus, device_path, "org.bluez.Device1", "Connect", None, 12000)
                return {"success": True, "output": "Connection successful"}
            except Exception as e:
                return {"success": False, "output": str(e)}

    run_cmd(["bluetoothctl", "trust", mac], timeout=3)
    rc, out, err = run_cmd(["bluetoothctl", "connect", mac], timeout=12)
    success = rc == 0 or "Connection successful" in out
    return {"success": success, "output": out + err}


def disconnect_device(mac):
    managed = _get_managed_objects()
    if managed is not None:
        bus, objects = managed
        _, _, device_path, _ = _find_adapter_and_device(objects, mac)
        if device_path:
            try:
                _dbus_call(bus, device_path, "org.bluez.Device1", "Disconnect", None, 6000)
                return {"success": True, "output": "Successful disconnected"}
            except Exception as e:
                return {"success": False, "output": str(e)}

    rc, out, err = run_cmd(["bluetoothctl", "disconnect", mac], timeout=6)
    success = rc == 0 or "Successful disconnected" in out
    return {"success": success, "output": out + err}


def remove_device(mac):
    managed = _get_managed_objects()
    if managed is not None:
        bus, objects = managed
        adapter_path, _, device_path, _ = _find_adapter_and_device(objects, mac)
        if adapter_path and device_path:
            try:
                _dbus_call(
                    bus,
                    adapter_path,
                    "org.bluez.Adapter1",
                    "RemoveDevice",
                    GLib.Variant("(o)", (device_path,)),
                    6000,
                )
                return {"success": True, "output": "Device removed"}
            except Exception as e:
                return {"success": False, "output": str(e)}

    rc, out, err = run_cmd(["bluetoothctl", "remove", mac], timeout=6)
    return {"success": rc == 0, "output": out + err}


def main():
    if len(sys.argv) < 2 or sys.argv[1] in ["status", "--json"]:
        print(json.dumps(get_status()))
    elif sys.argv[1] == "toggle-power":
        print(json.dumps(toggle_power()))
    elif sys.argv[1] == "power-on":
        print(json.dumps(set_power(True)))
    elif sys.argv[1] == "power-off":
        print(json.dumps(set_power(False)))
    elif sys.argv[1] == "scan-start":
        duration = 20
        if len(sys.argv) >= 3:
            try:
                duration = int(sys.argv[2])
            except ValueError:
                pass
        print(json.dumps(scan_start(duration)))
    elif sys.argv[1] == "scan-stop":
        print(json.dumps(scan_stop()))
    elif sys.argv[1] == "pair" and len(sys.argv) >= 3:
        print(json.dumps(pair_device(sys.argv[2])))
    elif sys.argv[1] == "connect" and len(sys.argv) >= 3:
        print(json.dumps(connect_device(sys.argv[2])))
    elif sys.argv[1] == "disconnect" and len(sys.argv) >= 3:
        print(json.dumps(disconnect_device(sys.argv[2])))
    elif sys.argv[1] == "remove" and len(sys.argv) >= 3:
        print(json.dumps(remove_device(sys.argv[2])))
    else:
        print(json.dumps({"error": f"Unknown command: {' '.join(sys.argv[1:])}"}))


if __name__ == "__main__":
    main()
