#!/usr/bin/env python3
import sys
import subprocess
import json
import re
import os
import signal

PID_FILE = "/tmp/quickshell_bt_scan.pid"

def run_cmd(cmd, timeout=8):
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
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
    if any(k in lower_name for k in ["headphone", "headset", "buds", "earphone", "wh-1000", "wf-1000", "soundcore", "freebuds", "galaxy buds"]) or any(k in lower_icon for k in ["headset", "audio"]):
        return "󰋋"
    if "speaker" in lower_name or "soundbar" in lower_name:
        return "󰓃"
    if "mouse" in lower_name or "mouse" in lower_icon:
        return "󰍽"
    if "keyboard" in lower_name or "keyboard" in lower_icon:
        return "󰌌"
    if any(k in lower_name for k in ["iphone", "pixel", "galaxy", "phone", "xiaomi", "redmi"]) or "phone" in lower_icon:
        return "󰏲"
    if any(k in lower_name for k in ["watch", "band", "vibe", "fit"]) or "watch" in lower_icon:
        return "󱌱"
    if any(k in lower_name for k in ["controller", "gamepad", "xbox", "dualsense", "dualshock"]):
        return "󰊴"
    return "󰂯"

def get_device_info(mac):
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
        "is_airpods": False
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
            info["paired"] = ("yes" in line)
        elif line.startswith("Trusted:"):
            info["trusted"] = ("yes" in line)
        elif line.startswith("Connected:"):
            info["connected"] = ("yes" in line)
        elif line.startswith("Icon:"):
            info["icon_type"] = line[5:].strip()
        elif "Battery Percentage:" in line:
            m = re.search(r'\((\d+)\)', line) or re.search(r'(\d+)%', line) or re.search(r'Battery Percentage:.*?(\d+)', line)
            if m:
                try:
                    info["battery"] = int(m.group(1))
                except ValueError:
                    pass

    disp_name = info["alias"] or info["name"] or mac
    info["is_airpods"] = ("airpod" in disp_name.lower())
    info["icon"] = get_device_icon(disp_name, info["icon_type"])
    return info

def get_status():
    rc, show_out, _ = run_cmd(["bluetoothctl", "show"], timeout=3)
    if rc != 0:
        return {
            "available": False,
            "powered": False,
            "discovering": False,
            "connected": False,
            "connected_count": 0,
            "primary_name": "",
            "primary_battery": -1,
            "primary_icon": "󰂲",
            "connected_devices": [],
            "paired_devices": [],
            "discovered_devices": []
        }

    powered = ("Powered: yes" in show_out)
    discovering = ("Discovering: yes" in show_out)

    if not powered:
        return {
            "available": True,
            "powered": False,
            "discovering": False,
            "connected": False,
            "connected_count": 0,
            "primary_name": "",
            "primary_battery": -1,
            "primary_icon": "󰂲",
            "connected_devices": [],
            "paired_devices": [],
            "discovered_devices": []
        }

    # Connected devices
    _, conn_out, _ = run_cmd(["bluetoothctl", "devices", "Connected"], timeout=3)
    connected_macs = set()
    connected_devices = []
    for line in conn_out.splitlines():
        parts = line.strip().split(" ", 2)
        if len(parts) >= 3 and parts[0] == "Device":
            mac = parts[1]
            connected_macs.add(mac)
            dev = get_device_info(mac)
            dev["connected"] = True
            connected_devices.append(dev)

    # Paired devices
    _, paired_out, _ = run_cmd(["bluetoothctl", "devices", "Paired"], timeout=3)
    paired_macs = set()
    paired_devices = []
    for line in paired_out.splitlines():
        parts = line.strip().split(" ", 2)
        if len(parts) >= 3 and parts[0] == "Device":
            mac = parts[1]
            paired_macs.add(mac)
            if mac not in connected_macs:
                dev = get_device_info(mac)
                dev["connected"] = False
                paired_devices.append(dev)

    # Discovered devices (cached or currently being scanned)
    _, all_out, _ = run_cmd(["bluetoothctl", "devices"], timeout=3)
    discovered_devices = []
    for line in all_out.splitlines():
        parts = line.strip().split(" ", 2)
        if len(parts) >= 3 and parts[0] == "Device":
            mac = parts[1]
            name = parts[2].strip()
            if mac in connected_macs or mac in paired_macs:
                continue
            # Filter out unnamed generic BLE MAC addresses unless nothing else exists
            is_raw_mac = bool(re.match(r'^[0-9A-Fa-f]{2}[-:][0-9A-Fa-f]{2}', name))
            is_airpod = ("airpod" in name.lower())
            discovered_devices.append({
                "mac": mac,
                "name": name,
                "alias": name,
                "paired": False,
                "connected": False,
                "trusted": False,
                "battery": -1,
                "icon": get_device_icon(name),
                "is_airpods": is_airpod,
                "is_raw_mac": is_raw_mac
            })

    # Sort discovered devices: AirPods first, then named devices, then raw MACs
    discovered_devices.sort(key=lambda d: (0 if d["is_airpods"] else (1 if not d.get("is_raw_mac") else 2), d["name"].lower()))
    # Limit discovered list to top 25 to keep UI fast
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
        "discovered_devices": discovered_devices
    }

def toggle_power():
    rc, show_out, _ = run_cmd(["bluetoothctl", "show"], timeout=3)
    if "Powered: yes" in show_out:
        run_cmd(["bluetoothctl", "power", "off"], timeout=5)
        return {"powered": False}
    else:
        run_cmd(["bluetoothctl", "power", "on"], timeout=5)
        run_cmd(["bluetoothctl", "pairable", "on"], timeout=3)
        return {"powered": True}

def scan_start(duration=20):
    # Stop existing scan if any
    scan_stop()
    proc = subprocess.Popen(
        ["bluetoothctl", "--timeout", str(duration), "scan", "on"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL
    )
    with open(PID_FILE, "w") as f:
        f.write(str(proc.pid))
    return {"status": "scanning", "pid": proc.pid}

def scan_stop():
    if os.path.exists(PID_FILE):
        try:
            with open(PID_FILE, "r") as f:
                pid = int(f.read().strip())
            os.kill(pid, signal.SIGTERM)
        except Exception:
            pass
        try:
            os.remove(PID_FILE)
        except Exception:
            pass
    run_cmd(["bluetoothctl", "scan", "off"], timeout=4)
    return {"status": "stopped"}

def pair_device(mac):
    run_cmd(["bluetoothctl", "pairable", "on"], timeout=3)
    run_cmd(["bluetoothctl", "agent", "on"], timeout=3)
    run_cmd(["bluetoothctl", "default-agent"], timeout=3)
    run_cmd(["bluetoothctl", "trust", mac], timeout=4)
    rc_pair, out_pair, err_pair = run_cmd(["bluetoothctl", "pair", mac], timeout=15)
    # Even if pair returned code 0 or not, attempt connect & trust
    run_cmd(["bluetoothctl", "trust", mac], timeout=4)
    rc_conn, out_conn, err_conn = run_cmd(["bluetoothctl", "connect", mac], timeout=12)
    success = (rc_conn == 0 or "Connection successful" in out_conn)
    return {
        "success": success,
        "pair_output": out_pair + err_pair,
        "conn_output": out_conn + err_conn
    }

def connect_device(mac):
    run_cmd(["bluetoothctl", "trust", mac], timeout=3)
    rc, out, err = run_cmd(["bluetoothctl", "connect", mac], timeout=12)
    success = (rc == 0 or "Connection successful" in out)
    return {"success": success, "output": out + err}

def disconnect_device(mac):
    rc, out, err = run_cmd(["bluetoothctl", "disconnect", mac], timeout=6)
    success = (rc == 0 or "Successful disconnected" in out)
    return {"success": success, "output": out + err}

def remove_device(mac):
    rc, out, err = run_cmd(["bluetoothctl", "remove", mac], timeout=6)
    return {"success": rc == 0, "output": out + err}

def main():
    if len(sys.argv) < 2 or sys.argv[1] in ["status", "--json"]:
        print(json.dumps(get_status()))
    elif sys.argv[1] == "toggle-power":
        print(json.dumps(toggle_power()))
    elif sys.argv[1] == "power-on":
        run_cmd(["bluetoothctl", "power", "on"], timeout=5)
        run_cmd(["bluetoothctl", "pairable", "on"], timeout=3)
        print(json.dumps({"powered": True}))
    elif sys.argv[1] == "power-off":
        run_cmd(["bluetoothctl", "power", "off"], timeout=5)
        print(json.dumps({"powered": False}))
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
