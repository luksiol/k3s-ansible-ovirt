#!/usr/bin/env python3.12
import sys
import yaml

if len(sys.argv) < 2:
    print("Użycie: ./generate_hosts.py <ścieżka_do_pliku.yaml>", file=sys.stderr)
    sys.exit(1)

input_yaml = sys.argv[1]

try:
    with open(input_yaml, "r") as f:
        data = yaml.safe_load(f)

    hosts = data.get("k3s", {}).get("vms", {})
    inventory = {"server": [], "agent": [], "nfs": []}

    def _format_label(l):
        """Formatuje etykietę do postaci name=value lub samego name."""
        name = l.get("name")
        if not name:
            return ""
        # Sprawdzamy czy klucz 'value' istnieje w słowniku etykiety
        if "value" in l and l.get("value") is not None:
            return f"{name}={l.get('value')}"
        return name

    for hostname, details in hosts.items():
        infra = details.get("infra", {})
        k3s = details.get("k3s", {})
        role = k3s.get("role")
        ip = infra.get("nic_ip_address", "")
        state = infra.get("state", "")

        if role in inventory:
            # Budowanie linii INI
            line = f'{hostname} ansible_host={ip} state={state}'
            inventory[role].append(line)


    output = []
    for role in ["server", "agent", "nfs"]:
        output.append(f"[{role}]")
        output.extend(inventory[role])

    output.append("[cluster:children]")
    output.append("server")
    output.append("agent")

    print("\n".join(output))

except FileNotFoundError:
    print(f"Błąd: Nie znaleziono pliku '{input_yaml}'", file=sys.stderr)
    sys.exit(1)
except Exception as e:
    print(f"Błąd krytyczny: {e}", file=sys.stderr)
    sys.exit(1)
