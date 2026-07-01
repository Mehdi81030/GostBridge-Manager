#!/bin/bash

# ============================================================================
#  Project: GostBridge Manager
#  Description: Advanced GOST Tunnel & Interface Management System
#  Version: 1.0.0
#  GitHub Base: https://github.com/go-gost/gost
# ============================================================================

# ─── Colors & Formatting ────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
WHITE='\033[1;37m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

# ─── Global Variables ────────────────────────────────────────────────────────
CURRENT_VERSION="1.0.0"
PROJECT_NAME="GostBridge Manager"
GOST_BIN="/usr/local/bin/gost"
GOST_CONFIG_DIR="/etc/gost"
GOST_SERVICE_DIR="/etc/systemd/system"
GOST_LOG_DIR="/var/log/gost"
GITHUB_REPO="go-gost/gost"
TUNNEL_CONFIG_FILE="${GOST_CONFIG_DIR}/tunnel.conf"

# ─── Utility Functions ───────────────────────────────────────────────────────

print_line() {
    printf "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
}

print_separator() {
    printf "${DIM}───────────────────────────────────────────────────────────────────${NC}\n"
}

print_banner() {
    clear
    echo ""
    printf "${MAGENTA}${BOLD}"
    echo "  +================================================================+"
    echo "  |                                                                |"
    echo "  |        ██████╗  ██████╗ ███████╗████████╗                      |"
    echo "  |       ██╔════╝ ██╔═══██╗██╔════╝╚══██╔══╝                      |"
    echo "  |       ██║  ███╗██║   ██║███████╗   ██║                         |"
    echo "  |       ██║   ██║██║   ██║╚════██║   ██║                         |"
    echo "  |       ╚██████╔╝╚██████╔╝███████║   ██║                         |"
    echo "  |        ╚═════╝  ╚═════╝ ╚══════╝   ╚═╝                         |"
    echo "  |                                                                |"
    printf "  |  ${CYAN}       %-30s v%-10s ${MAGENTA}      |\n" "$PROJECT_NAME" "$CURRENT_VERSION"
    printf "  |  ${YELLOW}     Iran <---> Kharej Tunnel Setup    ${MAGENTA}                    |\n"
    echo "  |                                                                |"
    echo "  +================================================================+"
    printf "${NC}\n"
}

print_success() { printf "  ${GREEN}[OK] $1${NC}\n"; }
print_error() { printf "  ${RED}[ERROR] $1${NC}\n"; }
print_warning() { printf "  ${YELLOW}[WARN] $1${NC}\n"; }
print_info() { printf "  ${CYAN}[INFO] $1${NC}\n"; }
print_step() { printf "  ${BLUE}>> $1${NC}\n"; }

press_enter() {
    echo ""
    printf "  ${DIM}Press Enter to continue...${NC}"
    read
}

# ─── Check Root ──────────────────────────────────────────────────────────────
check_root() {
    if [[ $EUID -ne 0 ]]; then
        print_error "This script must be run as root!"
        print_info "Run: sudo bash $0"
        exit 1
    fi
}

# ─── Detect Architecture & Core Installation ────────────────────────────────
detect_arch() {
    local arch=$(uname -m)
    case "$arch" in
        x86_64)  echo "amd64" ;;
        aarch64) echo "arm64" ;;
        armv7l)  echo "armv7" ;;
        armv6l)  echo "armv6" ;;
        i686|i386) echo "386" ;;
        *)
            print_error "Unsupported architecture: $arch"
            exit 1
            ;;
    esac
}

get_latest_version() {
    local version
    version=$(curl -sL "https://api.github.com/repos/${GITHUB_REPO}/releases/latest" | grep '"tag_name"' | sed -E 's/.*"([^"]+)".*/\1/')
    if [[ -z "$version" ]]; then
        version="v3.0.0-rc8" 
    fi
    echo "$version"
}

install_gost() {
    print_banner
    printf "  ${YELLOW}${BOLD}[*] Install / Update GOST Core${NC}\n"
    print_line
    echo ""

    if [[ -f "$GOST_BIN" ]]; then
        local current_ver=$($GOST_BIN -V 2>/dev/null | head -1 || echo "Unknown")
        print_info "Current core version: ${WHITE}${current_ver}${NC}"
    fi

    print_step "Checking latest core release from GitHub..."
    local version=$(get_latest_version)
    print_success "Target core version: ${WHITE}${version}${NC}"

    local arch=$(detect_arch)
    print_info "System architecture: ${WHITE}${arch}${NC}"

    local filename="gost_${version#v}_linux_${arch}.tar.gz"
    local download_url="https://github.com/${GITHUB_REPO}/releases/download/${version}/${filename}"

    print_step "Downloading core binaries..."
    local tmp_dir=$(mktemp -d)

    if curl -sL -o "${tmp_dir}/${filename}" "$download_url"; then
        print_success "Download complete."
    else
        print_error "Download failed. Please check network connection or proxy."
        rm -rf "$tmp_dir"
        press_enter
        return 1
    fi

    print_step "Extracting and setting up paths..."
    cd "$tmp_dir" && tar -xzf "$filename"

    if systemctl is-active --quiet gost 2>/dev/null; then
        systemctl stop gost
    fi

    cp gost "$GOST_BIN" && chmod +x "$GOST_BIN"
    mkdir -p "$GOST_CONFIG_DIR" "$GOST_LOG_DIR"
    cd / && rm -rf "$tmp_dir"

    if [[ -f "$GOST_BIN" ]]; then
        print_success "GOST Core installed successfully!"
        print_info "Path: ${WHITE}${GOST_BIN}${NC}"
    else
        print_error "Installation failed during binary placement."
    fi
    press_enter
}

uninstall_gost() {
    print_banner
    printf "  ${RED}${BOLD}[*] Uninstall GOST System${NC}\n"
    print_line
    echo ""

    printf "  ${YELLOW}Are you sure you want to uninstall GOST and delete all tunnels? (y/n): ${NC}"
    read -r confirm
    if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
        print_info "Cancelled."
        press_enter
        return
    fi

    print_step "Purging systemd core services..."
    for service_file in ${GOST_SERVICE_DIR}/gost*.service; do
        if [[ -f "$service_file" ]]; then
            local svc_name=$(basename "$service_file" .service)
            systemctl stop "$svc_name" 2>/dev/null || true
            systemctl disable "$svc_name" 2>/dev/null || true
            rm -f "$service_file"
        fi
    done
    systemctl daemon-reload

    rm -f "$GOST_BIN"
    rm -rf "$GOST_CONFIG_DIR" "$GOST_LOG_DIR"
    print_success "GOST Core and configurations wiped completely."
    press_enter
}

check_gost() {
    if [[ ! -f "$GOST_BIN" ]]; then
        print_error "GOST Core is missing!"
        printf "  ${YELLOW}Install required core components now? (y/n): ${NC}"
        read -r install_now
        if [[ "$install_now" == "y" || "$install_now" == "Y" ]]; then
            install_gost
        else
            return 1
        fi
    fi
    return 0
}

# ─── Systemd Engines & Configs ──────────────────────────────────────────────
create_service() {
    local service_name="$1"
    local gost_args="$2"
    local description="$3"

    cat > "${GOST_SERVICE_DIR}/${service_name}.service" << EOF
[Unit]
Description=GostBridge - ${description}
After=network.target
StartLimitIntervalSec=0

[Service]
Type=simple
ExecStart=${GOST_BIN} ${gost_args}
Restart=always
RestartSec=3
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable "${service_name}" &>/dev/null
    systemctl restart "${service_name}"

    if systemctl is-active --quiet "${service_name}"; then
        print_success "Tunnel service [${service_name}] deployed and Active."
    else
        print_error "Failed to initialize [${service_name}]"
        journalctl -u "${service_name}" --no-pager -n 5
    fi
}

save_tunnel_config() {
    mkdir -p "$GOST_CONFIG_DIR"
    echo "$1|$2|$3|$4|$5|$6|$7|$(date '+%Y-%m-%d %H:%M:%S')" >> "$TUNNEL_CONFIG_FILE"
}

get_tunnel_inputs() {
    echo ""
    printf "  ${CYAN}${BOLD}[*] Configure $1 Tunnel${NC}\n"
    print_separator
    echo ""

    printf "  ${YELLOW}Where is this server?${NC}\n"
    printf "    ${GREEN}1${NC}) ${WHITE}Kharej Server (Foreign)${NC}\n"
    printf "    ${GREEN}2${NC}) ${WHITE}Iran Server (Local)${NC}\n"
    echo ""
    printf "  ${CYAN}Choice [1-2]: ${NC}"
    read -r server_role

    case "$server_role" in
        1) SERVER_ROLE="kharej" ;;
        2) SERVER_ROLE="iran" ;;
        *) print_error "Invalid choice."; return 1 ;;
    esac

    echo ""
    if [[ "$SERVER_ROLE" == "kharej" ]]; then
        printf "  ${YELLOW}Kharej Tunnel Port: ${NC}"
        read -r TUNNEL_PORT
        REMOTE_IP=""
        REMOTE_PORT=""
        printf "  ${YELLOW}Destination Port (e.g. Xray Port): ${NC}"
        read -r TARGET_PORT
    else
        printf "  ${YELLOW}Kharej Server Public IP: ${NC}"
        read -r REMOTE_IP
        printf "  ${YELLOW}Kharej Tunnel Port: ${NC}"
        read -r TUNNEL_PORT
        printf "  ${YELLOW}Iran Port (to accept clients): ${NC}"
        read -r LOCAL_PORT
        printf "  ${YELLOW}Destination Port: ${NC}"
        read -r TARGET_PORT
    fi

    echo ""
    printf "  ${YELLOW}Set tunnel password? (y/n) [n]: ${NC}"
    read -r use_auth
    if [[ "$use_auth" == "y" || "$use_auth" == "Y" ]]; then
        AUTH_USER="gostbridge"
        if [[ "$SERVER_ROLE" == "kharej" ]]; then
            AUTH_PASS=$(tr -dc 'a-zA-Z0-9' </dev/urandom | head -c 24 2>/dev/null || echo "gostbridgeSecureToken")
            echo ""
            print_info "Password generated (copy to Iran server):"
            printf "  ${YELLOW}${BOLD}${AUTH_PASS}${NC}\n"
            echo ""
        else
            printf "  ${YELLOW}Tunnel Password (copy from Kharej server): ${NC}"
            read -r AUTH_PASS
            echo ""
        fi
    else
        AUTH_USER=""
        AUTH_PASS=""
    fi
    return 0
}

generate_service_name() {
    local safe_proto=$(echo "$1" | tr '+' '-')
    echo "gost-${safe_proto}-${2}"
}

build_auth() {
    if [[ -n "$AUTH_USER" && -n "$AUTH_PASS" ]]; then
        echo "${AUTH_USER}:${AUTH_PASS}@"
    fi
}

print_summary_box() {
    echo ""
    printf "  ${GREEN}+===============================================+${NC}\n"
    printf "  ${GREEN}|${NC}  ${BOLD}[OK] $1 Tunnel Created Successfully!${NC}     ${GREEN}|${NC}\n"
    printf "  ${GREEN}+===============================================+${NC}\n"
    echo ""
    if [[ "$SERVER_ROLE" == "kharej" ]]; then
        print_info "Role: Kharej Server"
        print_info "Port: ${TUNNEL_PORT}"
    else
        print_info "Role: Iran Server"
        print_info "Route: Port ${LOCAL_PORT} -> ${REMOTE_IP}:${TUNNEL_PORT}"
    fi
}

# ─── REFACTORED CORE: DRY Tunnel Engine ──────────────────────────────────────
setup_generic_tunnel() {
    local proto_display="$1"
    local proto_gost="$2"
    local is_relay="$3"
    local extra_query="$4"

    check_gost || return
    print_banner
    printf "  ${GREEN}${BOLD}[*] Deploying: ${proto_display}${NC}\n"
    print_line

    get_tunnel_inputs "$proto_display" || return

    local auth_str=""
    [[ "$is_relay" == "true" ]] && auth_str=$(build_auth)

    local svc_name
    local args=""

    if [[ "$SERVER_ROLE" == "kharej" ]]; then
        svc_name=$(generate_service_name "${proto_gost}-kharej" "$TUNNEL_PORT")
        if [[ "$is_relay" == "true" ]]; then
            args="-L ${proto_gost}://${auth_str}:${TUNNEL_PORT}${extra_query}"
        else
            args="-L ${proto_gost}://:${TUNNEL_PORT}/:${TARGET_PORT}"
        fi
        create_service "$svc_name" "$args" "${proto_display} Remote Server Node (Port ${TUNNEL_PORT})"
        save_tunnel_config "$proto_display" "kharej" "$TUNNEL_PORT" "" "$TARGET_PORT" "$svc_name" "$extra_query"
    else
        svc_name=$(generate_service_name "${proto_gost}-iran" "$LOCAL_PORT")
        if [[ "$is_relay" == "true" ]]; then
            args="-L tcp://:${LOCAL_PORT}/:${TARGET_PORT} -F ${proto_gost}://${auth_str}${REMOTE_IP}:${TUNNEL_PORT}${extra_query}"
        else
            args="-L ${proto_gost}://:${LOCAL_PORT}/${REMOTE_IP}:${TARGET_PORT}"
        fi
        create_service "$svc_name" "$args" "${proto_display} Local Gateway Node (Port ${LOCAL_PORT})"
        save_tunnel_config "$proto_display" "iran" "$LOCAL_PORT" "$REMOTE_IP" "$TARGET_PORT" "$svc_name" "$extra_query"
    fi

    print_summary_box "$proto_display"
    press_enter
}

# ─── Advanced Core Specializations ──────────────────────────────────────────
setup_multi_port_tunnel() {
    check_gost || return
    print_banner
    printf "  ${GREEN}${BOLD}[*] Multi-Port Tunnel${NC}\n"
    print_line
    echo ""

    printf "  ${YELLOW}Where is this server? 1) Kharej  2) Iran: ${NC}"
    read -r server_role
    echo ""

    if [[ "$server_role" == "2" ]]; then
        printf "  ${YELLOW}Kharej Server Public IP: ${NC}"
        read -r REMOTE_IP
    fi

    printf "  ${YELLOW}Enter ports (space-separated, e.g. 80 443 8080): ${NC}"
    read -r ports_input
    IFS=' ' read -ra PORTS <<< "$ports_input"

    echo ""
    printf "  ${YELLOW}Protocol Type:${NC}\n"
    printf "    ${GREEN}1${NC}) TCP\n"
    printf "    ${GREEN}2${NC}) UDP\n"
    echo ""
    printf "  ${CYAN}Choice [1-2]: ${NC}"
    read -r proto
    local protocol="tcp"
    [[ "$proto" == "2" ]] && protocol="udp"

    local args=""
    for port in "${PORTS[@]}"; do
        if [[ "$server_role" == "1" ]]; then
            args+=" -L ${protocol}://:${port}/:${port}"
        else
            args+=" -L ${protocol}://:${port}/${REMOTE_IP}:${port}"
        fi
    done

    local svc_name
    if [[ "$server_role" == "1" ]]; then
        SERVER_ROLE="kharej"
        svc_name=$(generate_service_name "multi-kharej" "${PORTS[0]}")
        create_service "$svc_name" "$args" "Multi-Port Kharej Core (${#PORTS[@]} Ports Indexed)"
        save_tunnel_config "Multi-Port" "kharej" "${ports_input}" "" "" "$svc_name" "protocol=${protocol}"
    else
        SERVER_ROLE="iran"
        svc_name=$(generate_service_name "multi-iran" "${PORTS[0]}")
        create_service "$svc_name" "$args" "Multi-Port Iran Gateway (${#PORTS[@]} Ports Indexed)"
        save_tunnel_config "Multi-Port" "iran" "${ports_input}" "$REMOTE_IP" "" "$svc_name" "protocol=${protocol}"
    fi

    print_success "Multi-port tunnel setup complete [${#PORTS[@]} ports]."
    press_enter
}

setup_reverse_tunnel() {
    check_gost || return
    print_banner
    printf "  ${GREEN}${BOLD}[*] Reverse Tunnel${NC}\n"
    print_line
    echo ""

    printf "  ${YELLOW}Where is this server?${NC}\n"
    printf "    ${GREEN}1${NC}) ${WHITE}Iran Server${NC}   (Receiver / Listener)\n"
    printf "    ${GREEN}2${NC}) ${WHITE}Kharej Server${NC} (Sender / Client)\n"
    echo ""
    printf "  ${CYAN}Choice [1-2]: ${NC}"
    read -r server_role

    echo ""
    printf "  ${YELLOW}Protocol Type:${NC}\n"
    printf "    ${GREEN}1${NC}) relay+tls\n"
    printf "    ${GREEN}2${NC}) relay+wss\n"
    printf "    ${GREEN}3${NC}) relay+grpc\n"
    printf "    ${GREEN}4${NC}) relay+quic\n"
    printf "    ${GREEN}5${NC}) relay+mwss\n"
    echo ""
    printf "  ${CYAN}Choice [1-5]: ${NC}"
    read -r proto_choice

    local protocol="relay+tls"
    case "$proto_choice" in
        2) protocol="relay+wss" ;;
        3) protocol="relay+grpc" ;;
        4) protocol="relay+quic" ;;
        5) protocol="relay+mwss" ;;
    esac

    if [[ "$server_role" == "1" ]]; then
        printf "  ${YELLOW}Iran Reverse Port: ${NC}"
        read -r TUNNEL_PORT

        printf "  ${YELLOW}Set tunnel password? (y/n) [n]: ${NC}"
        read -r use_auth
        local auth_str=""
        if [[ "$use_auth" == "y" || "$use_auth" == "Y" ]]; then
            AUTH_USER="gostbridge"
            AUTH_PASS=$(tr -dc 'a-zA-Z0-9' </dev/urandom | head -c 24 2>/dev/null || echo "gostbridgeSecureToken")
            auth_str="${AUTH_USER}:${AUTH_PASS}@"
            echo ""
            print_info "Password generated (copy to Kharej server):"
            printf "  ${YELLOW}${BOLD}${AUTH_PASS}${NC}\n"
            echo ""
        fi

        local svc_name=$(generate_service_name "rev-iran" "$TUNNEL_PORT")
        local args="-L ${protocol}://${auth_str}:${TUNNEL_PORT}?bind=true"
        create_service "$svc_name" "$args" "Reverse Master Listener Hub (Port ${TUNNEL_PORT})"
        save_tunnel_config "Reverse-${protocol}" "iran" "$TUNNEL_PORT" "" "" "$svc_name" "protocol=${protocol}"

    elif [[ "$server_role" == "2" ]]; then
        printf "  ${YELLOW}Iran Server Public IP: ${NC}"
        read -r REMOTE_IP
        printf "  ${YELLOW}Iran Reverse Port: ${NC}"
        read -r TUNNEL_PORT
        printf "  ${YELLOW}Iran Public Port (e.g. 443): ${NC}"
        read -r PUBLIC_PORT
        printf "  ${YELLOW}Local Destination Address (e.g. 127.0.0.1:8080): ${NC}"
        read -r LOCAL_SERVICE

        printf "  ${YELLOW}Tunnel Password (copy from Iran server): ${NC}"
        read -r AUTH_PASS
        local auth_str=""
        [[ -n "$AUTH_PASS" ]] && auth_str="gostbridge:${AUTH_PASS}@"

        local svc_name=$(generate_service_name "rev-kharej" "$PUBLIC_PORT")
        local args="-L rtcp://:${PUBLIC_PORT}/${LOCAL_SERVICE} -F ${protocol}://${auth_str}${REMOTE_IP}:${TUNNEL_PORT}?bind=true"
        create_service "$svc_name" "$args" "Reverse Client Node Engine (Mapping Port ${PUBLIC_PORT} -> ${LOCAL_SERVICE})"
        save_tunnel_config "Reverse-${protocol}" "kharej" "$PUBLIC_PORT" "$REMOTE_IP" "$TUNNEL_PORT" "$svc_name" "protocol=${protocol}"
    fi
    press_enter
}

# ─── Management Engines ──────────────────────────────────────────────────────
show_tunnel_status() {
    print_banner
    printf "  ${CYAN}${BOLD}[*] Tunnel Status${NC}\n"
    print_line
    echo ""

    local found=false
    printf "  ${WHITE}${BOLD}%-35s %-15s %-10s${NC}\n" "SERVICE NAME" "STATUS" "PORT"
    print_separator

    for service_file in ${GOST_SERVICE_DIR}/gost*.service; do
        if [[ -f "$service_file" ]]; then
            found=true
            local svc_name=$(basename "$service_file" .service)
            local status="${RED}Inactive${NC}"
            systemctl is-active --quiet "$svc_name" 2>/dev/null && status="${GREEN}Active${NC}"
            local port=$(echo "$svc_name" | grep -oP '\d+$' || echo "N/A")
            printf "  %-35s %-25b %-10s\n" "$svc_name" "$status" "$port"
        fi
    done

    [[ "$found" == false ]] && printf "  ${DIM}No active tunnels found.${NC}\n"

    if [[ -f "$TUNNEL_CONFIG_FILE" ]]; then
        echo ""
        printf "  ${YELLOW}${BOLD}Tunnel Deployment History:${NC}\n"
        print_separator
        printf "  ${WHITE}${BOLD}%-15s %-8s %-8s %-16s %-8s %-20s${NC}\n" "TYPE" "ROLE" "PORT" "REMOTE IP" "DESTINATION" "DATE"
        print_separator
        while IFS='|' read -r type role lport rip rport sname extra date; do
            printf "  %-15s %-8s %-8s %-16s %-8s %-20s\n" "$type" "$role" "$lport" "${rip:-'-'}" "${rport:-'-'}" "$date"
        done < "$TUNNEL_CONFIG_FILE"
    fi
    press_enter
}

stop_tunnel() {
    print_banner
    printf "  ${YELLOW}${BOLD}[*] Stop Tunnel${NC}\n"
    print_line
    echo ""

    local services=()
    local i=1
    for service_file in ${GOST_SERVICE_DIR}/gost*.service; do
        if [[ -f "$service_file" ]]; then
            local svc_name=$(basename "$service_file" .service)
            services+=("$svc_name")
            local status="${RED}Inactive${NC}"
            systemctl is-active --quiet "$svc_name" 2>/dev/null && status="${GREEN}Active${NC}"
            printf "    ${GREEN}${i}${NC}) %-35s %b\n" "$svc_name" "$status"
            ((i++))
        fi
    done

    if [[ ${#services[@]} -eq 0 ]]; then
        print_info "No tunnels found."
        press_enter
        return
    fi

    echo ""
    printf "    ${GREEN}${i}${NC}) ${RED}STOP ALL TUNNELS${NC}\n"
    echo ""
    printf "  ${CYAN}Choice (0 = Back): ${NC}"
    read -r choice

    if [[ "$choice" == "0" || -z "$choice" ]]; then
        return
    elif [[ "$choice" == "$i" ]]; then
        for svc in "${services[@]}"; do
            systemctl stop "$svc" 2>/dev/null
        done
        print_success "All tunnels stopped."
    elif [[ "$choice" -ge 1 && "$choice" -lt "$i" ]]; then
        local idx=$((choice - 1))
        systemctl stop "${services[$idx]}" 2>/dev/null
        print_success "Stopped: ${services[$idx]}"
    else
        print_error "Invalid choice."
    fi
    press_enter
}

restart_tunnel() {
    print_banner
    printf "  ${GREEN}${BOLD}[*] Restart Tunnel${NC}\n"
    print_line
    echo ""

    local services=()
    local i=1
    for service_file in ${GOST_SERVICE_DIR}/gost*.service; do
        if [[ -f "$service_file" ]]; then
            local svc_name=$(basename "$service_file" .service)
            services+=("$svc_name")
            printf "    ${GREEN}${i}${NC}) ${WHITE}${svc_name}${NC}\n"
            ((i++))
        fi
    done

    if [[ ${#services[@]} -eq 0 ]]; then
        print_info "No tunnels found."
        press_enter
        return
    fi

    echo ""
    printf "    ${GREEN}${i}${NC}) ${CYAN}RESTART ALL TUNNELS${NC}\n"
    echo ""
    printf "  ${CYAN}Choice (0 = Back): ${NC}"
    read -r choice

    if [[ "$choice" == "0" || -z "$choice" ]]; then
        return
    elif [[ "$choice" == "$i" ]]; then
        for svc in "${services[@]}"; do
            systemctl restart "$svc" 2>/dev/null
        done
        print_success "All tunnels restarted."
    elif [[ "$choice" -ge 1 && "$choice" -lt "$i" ]]; then
        local idx=$((choice - 1))
        systemctl restart "${services[$idx]}" 2>/dev/null
        print_success "Restarted: ${services[$idx]}"
    else
        print_error "Invalid choice."
    fi
    press_enter
}

delete_tunnel() {
    print_banner
    printf "  ${RED}${BOLD}[*] Delete Tunnel${NC}\n"
    print_line
    echo ""

    local services=()
    local i=1
    for service_file in ${GOST_SERVICE_DIR}/gost*.service; do
        if [[ -f "$service_file" ]]; then
            local svc_name=$(basename "$service_file" .service)
            services+=("$svc_name")
            printf "    ${GREEN}${i}${NC}) ${WHITE}${svc_name}${NC}\n"
            ((i++))
        fi
    done

    if [[ ${#services[@]} -eq 0 ]]; then
        print_info "No tunnels found to delete."
        press_enter
        return
    fi

    echo ""
    printf "    ${GREEN}${i}${NC}) ${RED}DELETE ALL TUNNELS${NC}\n"
    echo ""
    printf "  ${CYAN}Choice (0 = Back): ${NC}"
    read -r choice

    if [[ "$choice" == "0" || -z "$choice" ]]; then
        return
    fi

    printf "  ${RED}Are you sure? Tunnel will be permanently deleted! (y/n): ${NC}"
    read -r confirm
    [[ "$confirm" != "y" && "$confirm" != "Y" ]] && return

    if [[ "$choice" == "$i" ]]; then
        for svc in "${services[@]}"; do
            systemctl stop "$svc" 2>/dev/null
            systemctl disable "$svc" 2>/dev/null
            rm -f "${GOST_SERVICE_DIR}/${svc}.service"
        done
        systemctl daemon-reload
        > "$TUNNEL_CONFIG_FILE"
        print_success "All tunnels deleted."
    elif [[ "$choice" -ge 1 && "$choice" -lt "$i" ]]; then
        local idx=$((choice - 1))
        local svc="${services[$idx]}"
        systemctl stop "$svc" 2>/dev/null
        systemctl disable "$svc" 2>/dev/null
        rm -f "${GOST_SERVICE_DIR}/${svc}.service"
        systemctl daemon-reload
        print_success "Deleted: ${svc}"
    else
        print_error "Invalid choice."
    fi
    press_enter
}

view_logs() {
    print_banner
    printf "  ${CYAN}${BOLD}[*] View Logs${NC}\n"
    print_line
    echo ""

    local services=()
    local i=1
    for service_file in ${GOST_SERVICE_DIR}/gost*.service; do
        if [[ -f "$service_file" ]]; then
            local svc_name=$(basename "$service_file" .service)
            services+=("$svc_name")
            printf "    ${GREEN}${i}${NC}) ${WHITE}${svc_name}${NC}\n"
            ((i++))
        fi
    done

    if [[ ${#services[@]} -eq 0 ]]; then
        print_info "No tunnels found."
        press_enter
        return
    fi

    echo ""
    printf "  ${CYAN}Choice (0 = Back): ${NC}"
    read -r choice

    if [[ "$choice" -ge 1 && "$choice" -lt "$i" ]]; then
        local idx=$((choice - 1))
        echo ""
        print_info "Last 35 lines of logs for [${services[$idx]}]:"
        print_separator
        journalctl -u "${services[$idx]}" --no-pager -n 35
        print_separator
        echo ""
        print_warning "For live logs, run this command manually:"
        print_info "journalctl -u ${services[$idx]} -f -n 50"
    else
        print_error "Invalid choice."
    fi
    press_enter
}

show_system_info() {
    print_banner
    printf "  ${CYAN}${BOLD}[*] System Info${NC}\n"
    print_line
    echo ""

    local ver="Not Installed"
    [[ -f "$GOST_BIN" ]] && ver=$($GOST_BIN -V 2>/dev/null | head -1 | awk '{print $NF}')
    
    printf "  ${WHITE}GOST Version:${NC}      ${GREEN}${ver}${NC}\n"
    printf "  ${WHITE}OS Version:${NC}        $(cat /etc/os-release 2>/dev/null | grep PRETTY_NAME | cut -d'"' -f2 || uname -s)\n"
    printf "  ${WHITE}Kernel Spec:${NC}       $(uname -r)\n"
    printf "  ${WHITE}Architecture:${NC}      $(uname -m)\n"

    local public_ip=$(curl -s --max-time 3 https://api.ipify.org 2>/dev/null || echo "Error")
    printf "  ${WHITE}Public IP:${NC}         ${YELLOW}${public_ip}${NC}\n"
    printf "  ${WHITE}Internal IP:${NC}       $(hostname -I 2>/dev/null | awk '{print $1}' || echo "Unknown")\n"
    printf "  ${WHITE}RAM Memory:${NC}        $(free -h 2>/dev/null | awk '/^Mem:/ {printf "%s / %s", $3, $2}' || echo 'Unknown')\n"

    local active_count=0
    for service_file in ${GOST_SERVICE_DIR}/gost*.service; do
        if [[ -f "$service_file" ]]; then
            systemctl is-active --quiet "$(basename "$service_file" .service)" 2>/dev/null && ((active_count++))
        fi
    done
    printf "  ${WHITE}Active Tunnels:${NC}      ${GREEN}${active_count}${NC}\n"
    press_enter
}

# ─── Network Interface Pipelines (WireGuard / GRE) ──────────────────────────
configure_wireguard_tunnel() {
    print_banner
    printf "  ${CYAN}${BOLD}[*] Setup WireGuard Tunnel${NC}\n"
    print_line
    echo ""

    if ! command -v wg &> /dev/null; then
        print_step "Installing WireGuard..."
        apt-get update -y && apt-get install wireguard iptables -y
        print_success "WireGuard installed successfully."
    fi

    printf "  ${YELLOW}Interface number (e.g. 0 for wg0) [0]: ${NC}"
    read -r wg_index
    wg_index=$(echo "$wg_index" | tr -cd '0-9')
    [[ -z "$wg_index" ]] && wg_index="0"
    local name="wg${wg_index}"

    printf "  ${YELLOW}Where is this server?${NC}\n"
    printf "    ${GREEN}1${NC}) ${WHITE}Iran Server${NC}\n"
    printf "    ${GREEN}2${NC}) ${WHITE}Kharej Server${NC}\n"
    echo ""
    printf "  ${CYAN}Choice [1-2]: ${NC}"
    read -r wg_role

    mkdir -p /etc/wireguard
    
    if [[ ! -f /etc/wireguard/private_${name}.key ]]; then
        print_step "Generating keys..."
        wg genkey | tee /etc/wireguard/private_${name}.key | wg pubkey > /etc/wireguard/public_${name}.key
        chmod 600 /etc/wireguard/private_${name}.key
    fi
    
    local my_private_key=$(cat /etc/wireguard/private_${name}.key)
    local my_public_key=$(cat /etc/wireguard/public_${name}.key)

    echo ""
    print_info "Your Public Key:"
    printf "  ${YELLOW}${BOLD}${my_public_key}${NC}\n"
    print_info "Give this key to the other server."
    echo ""

    if [[ "$wg_role" == "1" ]]; then
        printf "  ${YELLOW}WireGuard Port [$((51820 + wg_index))]: ${NC}"
        read -r WG_PORT
        [[ -z "$WG_PORT" ]] && WG_PORT="$((51820 + wg_index))"

        printf "  ${YELLOW}Internal IP of this server [10.0.${wg_index}.1]: ${NC}"
        read -r LOCAL_WG_IP
        [[ -z "$LOCAL_WG_IP" ]] && LOCAL_WG_IP="10.0.${wg_index}.1"

        printf "  ${YELLOW}Internal IP of other server [10.0.${wg_index}.2]: ${NC}"
        read -r PEER_WG_IP
        [[ -z "$PEER_WG_IP" ]] && PEER_WG_IP="10.0.${wg_index}.2"
        
        printf "  ${YELLOW}Kharej server Public Key: ${NC}"
        read -r PEER_PUBLIC_KEY
        
        if [[ -z "$PEER_PUBLIC_KEY" ]]; then
            print_error "Public key not entered."
            press_enter; return
        fi

        cat > /etc/wireguard/${name}.conf << EOF
[Interface]
PrivateKey = ${my_private_key}
Address = ${LOCAL_WG_IP}/24
ListenPort = ${WG_PORT}

[Peer]
PublicKey = ${PEER_PUBLIC_KEY}
AllowedIPs = ${PEER_WG_IP}/32
EOF

    elif [[ "$wg_role" == "2" ]]; then
        printf "  ${YELLOW}Iran server Public IP: ${NC}"
        read -r IRAN_PUB_IP
        printf "  ${YELLOW}Iran WireGuard Port [$((51820 + wg_index))]: ${NC}"
        read -r WG_PORT
        [[ -z "$WG_PORT" ]] && WG_PORT="$((51820 + wg_index))"

        printf "  ${YELLOW}Internal IP of this server [10.0.${wg_index}.2]: ${NC}"
        read -r LOCAL_WG_IP
        [[ -z "$LOCAL_WG_IP" ]] && LOCAL_WG_IP="10.0.${wg_index}.2"

        printf "  ${YELLOW}Internal IP of other server [10.0.${wg_index}.1]: ${NC}"
        read -r PEER_WG_IP
        [[ -z "$PEER_WG_IP" ]] && PEER_WG_IP="10.0.${wg_index}.1"
        
        printf "  ${YELLOW}Iran server Public Key: ${NC}"
        read -r PEER_PUBLIC_KEY
        
        if [[ -z "$IRAN_PUB_IP" || -z "$PEER_PUBLIC_KEY" ]]; then
            print_error "Required information missing."
            press_enter; return
        fi

        cat > /etc/wireguard/${name}.conf << EOF
[Interface]
PrivateKey = ${my_private_key}
Address = ${LOCAL_WG_IP}/24

[Peer]
PublicKey = ${PEER_PUBLIC_KEY}
Endpoint = ${IRAN_PUB_IP}:${WG_PORT}
AllowedIPs = ${PEER_WG_IP}/32
PersistentKeepalive = 25
EOF
    fi

    print_step "Starting..."
    systemctl enable wg-quick@${name} &>/dev/null || true
    systemctl restart wg-quick@${name}
    print_success "WireGuard tunnel activated [IP: ${LOCAL_WG_IP}]."
    press_enter
}

configure_gre_tunnel() {
    print_banner
    printf "  ${CYAN}${BOLD}[*] Setup GRE Tunnel${NC}\n"
    print_line
    echo ""

    printf "  ${YELLOW}GRE interface number (e.g. 1 for gre1) [1]: ${NC}"
    read -r gre_index
    gre_index=$(echo "$gre_index" | tr -cd '0-9')
    [[ -z "$gre_index" ]] && gre_index="1"
    local name="gre${gre_index}"

    printf "  ${YELLOW}Where is this server?${NC}\n"
    printf "    ${GREEN}1${NC}) Iran\n"
    printf "    ${GREEN}2${NC}) Kharej\n"
    echo ""
    printf "  ${CYAN}Choice [1-2]: ${NC}"
    read -r gre_role

    local local_pub_detected=$(curl -s --max-time 3 https://api.ipify.org || echo "")

    echo ""
    printf "  ${YELLOW}Public IP of this server [Default: ${local_pub_detected}]: ${NC}"
    read -r local_pub
    [[ -z "$local_pub" ]] && local_pub="${local_pub_detected}"

    printf "  ${YELLOW}Public IP of other server: ${NC}"
    read -r remote_pub

    local default_local="10.10.${gre_index}.1"
    local default_remote="10.10.${gre_index}.2"
    if [[ "$gre_role" == "2" ]]; then
        default_local="10.10.${gre_index}.2"
        default_remote="10.10.${gre_index}.1"
    fi

    printf "  ${YELLOW}Internal GRE IP of this server [${default_local}]: ${NC}"
    read -r local_tunnel
    [[ -z "$local_tunnel" ]] && local_tunnel="${default_local}"

    printf "  ${YELLOW}Internal GRE IP of other server [${default_remote}]: ${NC}"
    read -r remote_tunnel
    [[ -z "$remote_tunnel" ]] && remote_tunnel="${default_remote}"

    if [[ -z "$local_pub" || -z "$remote_pub" ]]; then
        print_error "Public IP not entered."; press_enter; return
    fi

    cat > /etc/systemd/system/${name}.service << EOF
[Unit]
Description=Native Kernel GRE Tunnel Pipeline ${name}
After=network.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStartPre=/sbin/modprobe ip_gre
ExecStart=/sbin/ip tunnel add ${name} mode gre remote ${remote_pub} local ${local_pub} ttl 255
ExecStart=/sbin/ip link set ${name} up
ExecStart=/sbin/ip addr add ${local_tunnel}/24 dev ${name}
ExecStop=/sbin/ip link set ${name} down
ExecStop=/sbin/ip tunnel del ${name}

[Install]
WantedBy=multi-user.target
EOF

    print_step "Starting..."
    systemctl daemon-reload
    systemctl enable ${name} &>/dev/null || true
    systemctl restart ${name}
    print_success "GRE tunnel activated [IP: ${local_tunnel}]."
    press_enter
}

manage_tunnel_interfaces() {
    print_banner
    printf "  ${CYAN}${BOLD}[*] Manage Network Interfaces${NC}\n"
    print_line
    echo ""

    local interfaces=()
    local i=1

    for conf in /etc/wireguard/wg*.conf; do
        if [[ -f "$conf" ]]; then
            local name=$(basename "$conf" .conf)
            interfaces+=("wg|${name}")
            local status="${RED}Down${NC}"
            ip link show "$name" &>/dev/null && status="${GREEN}Active${NC}"
            printf "    ${GREEN}${i}${NC}) %-12s %b (WireGuard Framework)\n" "$name" "$status"
            ((i++))
        fi
    done

    for svc in /etc/systemd/system/gre*.service; do
        if [[ -f "$svc" ]]; then
            local name=$(basename "$svc" .service)
            interfaces+=("gre|${name}")
            local status="${RED}Down${NC}"
            ip link show "$name" &>/dev/null && status="${GREEN}Active${NC}"
            printf "    ${GREEN}${i}${NC}) %-12s %b (GRE Standard Framework)\n" "$name" "$status"
            ((i++))
        fi
    done

    if [[ ${#interfaces[@]} -eq 0 ]]; then
        print_info "No network interfaces found."
        press_enter; return
    fi

    echo ""
    printf "  ${CYAN}Choice (0 = Back): ${NC}"
    read -r choice

    if [[ "$choice" -ge 1 && "$choice" -lt "$i" ]]; then
        local idx=$((choice - 1))
        IFS='|' read -r type name <<< "${interfaces[$idx]}"
        
        echo ""
        printf "  ${YELLOW}Actions for [${name}]:${NC}\n"
        printf "    ${GREEN}1${NC}) Start / Restart\n"
        printf "    ${GREEN}2${NC}) Stop\n"
        printf "    ${GREEN}3${NC}) Delete completely\n"
        echo ""
        printf "  ${CYAN}Choice: ${NC}"
        read -r action
        
        if [[ "$action" == "1" ]]; then
            [[ "$type" == "wg" ]] && systemctl restart wg-quick@${name} || systemctl restart ${name}
            print_success "Restarted."
        elif [[ "$action" == "2" ]]; then
            [[ "$type" == "wg" ]] && systemctl stop wg-quick@${name} || systemctl stop ${name}
            print_success "Stopped."
        elif [[ "$action" == "3" ]]; then
            printf "  ${RED}Delete interface? (y/n): ${NC}"
            read -r confirm
            if [[ "$confirm" == "y" || "$confirm" == "Y" ]]; then
                if [[ "$type" == "wg" ]]; then
                    systemctl stop wg-quick@${name} &>/dev/null || true
                    systemctl disable wg-quick@${name} &>/dev/null || true
                    rm -f /etc/wireguard/${name}.conf /etc/wireguard/*_${name}.key
                else
                    systemctl stop ${name} &>/dev/null || true
                    systemctl disable ${name} &>/dev/null || true
                    rm -f /etc/systemd/system/${name}.service
                    systemctl daemon-reload
                fi
                ip link del ${name} &>/dev/null || true
                print_success "Interface ${name} deleted."
            fi
        fi
    fi
    press_enter
}

# ─── Display Interface Menus ────────────────────────────────────────────────
setup_local_ip_tunnel() {
    while true; do
        print_banner
        printf "  ${CYAN}${BOLD}[*] Network Tunnels (WireGuard / GRE)${NC}\n"
        print_line
        echo ""
        printf "    ${GREEN}1${NC}) ${WHITE}Setup WireGuard Tunnel${NC}\n"
        printf "    ${GREEN}2${NC}) ${WHITE}Setup GRE Tunnel${NC}\n"
        printf "    ${GREEN}3${NC}) ${WHITE}Manage Interfaces${NC}\n"
        echo ""
        print_line
        printf "    ${YELLOW}0${NC}) Back\n"
        echo ""
        printf "  ${CYAN}${BOLD}  Choice: ${NC}"
        read -r tunnel_choice

        case "$tunnel_choice" in
            1) configure_wireguard_tunnel ;;
            2) configure_gre_tunnel ;;
            3) manage_tunnel_interfaces ;;
            0) return ;;
        esac
    done
}

tunnel_methods_menu() {
    while true; do
        print_banner
        printf "  ${CYAN}${BOLD}[*] Select Tunnel Type${NC}\n"
        print_line
        echo ""
        printf "  ${WHITE}${BOLD} Simple Port Forward:${NC}\n"
        printf "    ${GREEN} 1${NC}) TCP                                   ${DIM}[Direct Forward]${NC}\n"
        printf "    ${GREEN} 2${NC}) UDP                                   ${DIM}[Game / DNS]${NC}\n"
        echo ""
        printf "  ${WHITE}${BOLD} Encrypted Tunnel:${NC}\n"
        printf "    ${GREEN} 3${NC}) Relay + TLS                            ${DIM}[TLS Encrypted]${NC}\n"
        printf "    ${GREEN} 4${NC}) WSS (Secure WebSocket)                 ${DIM}[CDN-Ready]${NC}\n"
        printf "    ${GREEN} 5${NC}) WS (Plain WebSocket)                   ${DIM}[Unencrypted Proxy]${NC}\n"
        printf "    ${GREEN} 6${NC}) gRPC                                   ${DIM}[gRPC stream]${NC}\n"
        printf "    ${GREEN} 7${NC}) QUIC                                   ${DIM}[Fast UDP]${NC}\n"
        printf "    ${GREEN} 8${NC}) PHT                                    ${DIM}[HTTP Obfuscation]${NC}\n"
        printf "    ${GREEN} 9${NC}) SSH                                    ${DIM}[SSH Tunnel]${NC}\n"
        printf "    ${GREEN}10${NC}) H2 (HTTP/2)                            ${DIM}[HTTP/2 Stream]${NC}\n"
        printf "    ${GREEN}11${NC}) KCP                                    ${DIM}[Fast UDP Stream]${NC}\n"
        echo ""
        printf "  ${WHITE}${BOLD} Advanced Tunnels:${NC}\n"
        printf "    ${GREEN}12${NC}) mTLS (Multiplexed TLS)${NC}\n"
        printf "    ${GREEN}13${NC}) mWSS (Multiplexed WSS)${NC}\n"
        printf "    ${GREEN}14${NC}) WOTT (WSS + Custom Path)${NC}\n"
        printf "    ${GREEN}15${NC}) Socks5 + TLS                            ${DIM}[Secure Socks5 Proxy]${NC}\n"
        echo ""
        printf "  ${WHITE}${BOLD} Reverse & Multi-Port:${NC}\n"
        printf "    ${GREEN}16${NC}) Multi-Port Tunnel${NC}\n"
        printf "    ${GREEN}17${NC}) Reverse Tunnel                          ${DIM}[Firewall Bypass]${NC}\n"
        echo ""
        print_line
        printf "    ${YELLOW} 0${NC}) Back\n"
        echo ""
        printf "  ${CYAN}${BOLD}  Choice: ${NC}"
        read -r choice

        case "$choice" in
            1)  setup_generic_tunnel "TCP" "tcp" "false" ;;
            2)  setup_generic_tunnel "UDP" "udp" "false" ;;
            3)  setup_generic_tunnel "Relay + TLS" "relay+tls" "true" ;;
            4)  setup_generic_tunnel "WSS" "relay+wss" "true" ;;
            5)  setup_generic_tunnel "WS" "relay+ws" "true" ;;
            6)  setup_generic_tunnel "gRPC" "relay+grpc" "true" ;;
            7)  setup_generic_tunnel "QUIC" "relay+quic" "true" ;;
            8)  setup_generic_tunnel "PHT" "relay+pht" "true" ;;
            9)  setup_generic_tunnel "SSH" "relay+ssh" "true" ;;
           10)  setup_generic_tunnel "H2" "relay+h2" "true" ;;
           11)  setup_generic_tunnel "KCP" "relay+kcp" "true" ;;
           12)  setup_generic_tunnel "mTLS" "relay+mtls" "true" ;;
           13)  setup_generic_tunnel "mWSS" "relay+mwss" "true" ;;
            14)  
                print_banner
                printf "  ${GREEN}${BOLD}[14] Setup WOTT Path${NC}\n"
                print_line
                printf "  ${YELLOW}WebSocket Path [/ws]: ${NC}"
                read -r WS_PATH
                [[ -z "$WS_PATH" ]] && WS_PATH="/ws"
                setup_generic_tunnel "WOTT" "relay+wss" "true" "?path=${WS_PATH}"
                ;;
           15)  setup_generic_tunnel "Socks5 + TLS" "socks5+tls" "true" ;;
           16)  setup_multi_port_tunnel ;;
           17)  setup_reverse_tunnel ;;
            0)  return ;;
            *)  print_error "Invalid choice."; sleep 1 ;;
        esac
    done
}

management_menu() {
    while true; do
        print_banner
        printf "  ${CYAN}${BOLD}[*] Manage Tunnels${NC}\n"
        print_line
        echo ""
        printf "    ${GREEN}1${NC}) Tunnel Status\n"
        printf "    ${GREEN}2${NC}) Restart Tunnel\n"
        printf "    ${GREEN}3${NC}) Stop Tunnel\n"
        printf "    ${GREEN}4${NC}) Delete Tunnel\n"
        printf "    ${GREEN}5${NC}) View Logs\n"
        printf "    ${GREEN}6${NC}) System Info\n"
        echo ""
        print_line
        printf "    ${YELLOW}0${NC}) Back\n"
        echo ""
        printf "  ${CYAN}${BOLD}  Choice: ${NC}"
        read -r choice

        case "$choice" in
            1) show_tunnel_status ;;
            2) restart_tunnel ;;
            3) stop_tunnel ;;
            4) delete_tunnel ;;
            5) view_logs ;;
            6) show_system_info ;;
            0) return ;;
            *) print_error "Invalid choice."; sleep 1 ;;
        esac
    done
}

main_menu() {
    while true; do
        print_banner

        local gost_status="${RED}Not Installed${NC}"
        if [[ -f "$GOST_BIN" ]]; then
            local gost_ver=$($GOST_BIN -V 2>/dev/null | head -1 | awk '{print $NF}' || echo "")
            gost_status="${GREEN}Core Installed (${gost_ver})${NC}"
        fi

        local active_tunnels=0
        for sf in ${GOST_SERVICE_DIR}/gost*.service; do
            if [[ -f "$sf" ]]; then
                systemctl is-active --quiet "$(basename "$sf" .service)" 2>/dev/null && ((active_tunnels++))
            fi
        done

        local wg_status="${RED}Down${NC}"
        ip link show wg0 &>/dev/null && wg_status="${GREEN}Online${NC}"

        printf "  ${DIM}-------------------------------------------------------------${NC}\n"
        printf "  ${WHITE}  GOST: %b  ${DIM}|${NC}  ${WHITE}WG Link: %b  ${DIM}|${NC}  ${WHITE}Tunnels: ${GREEN}${active_tunnels}${NC}\n" "$gost_status" "$wg_status"
        printf "  ${DIM}-------------------------------------------------------------${NC}\n"
        echo ""
        printf "    ${GREEN}1${NC}) ${WHITE}Install / Update GOST Core${NC}\n"
        printf "    ${GREEN}2${NC}) ${WHITE}Create New Tunnel${NC}\n"
        printf "    ${GREEN}3${NC}) ${WHITE}Manage Tunnels${NC}\n"
        printf "    ${GREEN}4${NC}) ${WHITE}System info${NC}\n"
        printf "    ${GREEN}5${NC}) ${WHITE}Create IP Local${NC}\n"
        printf "    ${GREEN}6${NC}) ${RED}Delete Everything${NC}\n"
        echo ""
        print_line
        printf "    ${RED}0${NC}) Exit\n"
        echo ""
        printf "  ${CYAN}${BOLD}  Choice: ${NC}"
        read -r choice

        case "$choice" in
            1) install_gost ;;
            2) tunnel_methods_menu ;;
            3) management_menu ;;
            4) show_system_info ;;
            5) setup_local_ip_tunnel ;;
            6) uninstall_gost ;;
            0)
                echo ""
                print_success "Session terminated. Secure bridges maintained."
                echo ""
                exit 0
                ;;
            *)
                print_error "Invalid choice."
                sleep 1
                ;;
        esac
    done
}

# ════════════════════════════════════════════════════════════════════════════
#  APPLICATION ENTRY POINT
# ════════════════════════════════════════════════════════════════════════════

check_root
main_menu