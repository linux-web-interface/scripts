
#!/usr/bin/env bash
# LWI Repository Update Script
# Usage: update.sh [-f] [-b] [-h]

set -Eeuo pipefail

FE_DIR="/var/www/lwi-fe"
BE_DIR="/opt/lwi-be"
FE_REPO="https://github.com/linux-web-interface/frontend.git"
BE_REPO="https://github.com/linux-web-interface/backend.git"

log() { printf '[INFO] %s\n' "$*"; }
err() { printf '[ERROR] %s\n' "$*" >&2; exit 1; }

# ==========================================
# ARGUMENTS
# ==========================================

show_help() {
    echo "=========================================="
    echo "          LWI UPDATE SCRIPT"
    echo "=========================================="
    echo "Usage: update.sh [OPTIONS]"
    echo
    echo "Options:"
    echo "  -f    Update Frontend saja"
    echo "  -b    Update Backend saja"
    echo "  -fb   Update Frontend dan Backend"
    echo "  -bf   Update Frontend dan Backend"
    echo "  -h    Menampilkan bantuan"
    echo
    echo "Contoh:"
    echo "  update.sh       Menu interaktif"
    echo "  update.sh -f    Update Frontend"
    echo "  update.sh -b    Update Backend"
    echo "  update.sh -fb   Update keduanya"
    echo "=========================================="
}

UPDATE_FE=0
UPDATE_BE=0

if [[ $# -gt 0 ]]; then
    for arg in "$@"; do
        if [[ "$arg" == "-h" ]]; then
            show_help
            exit 0
        fi

        if [[ "$arg" != -* || "$arg" == "-" ]]; then
            err "Parameter tidak valid: $arg"
        fi

        # Baca setiap karakter setelah tanda "-"
        flags="${arg#-}"

        for (( i=0; i<${#flags}; i++ )); do
            flag="${flags:i:1}"

            case "$flag" in
                f)
                    UPDATE_FE=1
                    ;;
                b)
                    UPDATE_BE=1
                    ;;
                *)
                    err "Parameter tidak dikenal: -$flag"
                    ;;
            esac
        done
    done

    if [[ "$UPDATE_FE" -eq 0 && "$UPDATE_BE" -eq 0 ]]; then
        err "Tidak ada parameter yang dipilih."
    fi
fi

# ==========================================
# ROOT CHECK
# ==========================================

[[ "$EUID" -eq 0 ]] || err "Jalankan skrip dengan sudo: sudo $0"

# ==========================================
# APT
# ==========================================

APT_UPDATED=0

run_apt_update_once() {
    if [[ "$APT_UPDATED" -eq 0 ]]; then
        log "Memperbarui repositori sistem (apt update)..."
        apt update
        APT_UPDATED=1
    fi
}

# ==========================================
# GIT CHECK
# ==========================================

if ! command -v git &>/dev/null; then
    run_apt_update_once
    log "Menginstal git..."
    apt install -y git
fi

# ==========================================
# CLONE / UPDATE
# ==========================================

clone_or_update() {
    local dir="$1"
    local name="$2"
    local repo_url="$3"

    if [[ -d "$dir" ]]; then
        log "Direktori $name ($dir) sudah ada."

        read -rp "Apakah Anda ingin memperbarui/menimpa isinya? (y/N): " choice

        if [[ "$choice" =~ ^[Yy]$ ]]; then
            log "Membersihkan dan melakukan clone ulang untuk $name..."

            rm -rf "$dir"
            git clone "$repo_url" "$dir"

            chown -R root:root "$dir"
            chmod 755 "$dir"
        else
            log "Melewati pembaruan clone untuk $name."
        fi
    else
        log "Direktori $name belum ada. Melakukan clone repository..."

        git clone "$repo_url" "$dir"

        chown -R root:root "$dir"
        chmod 755 "$dir"
    fi
}

# ==========================================
# FRONTEND BUILD
# ==========================================

setup_frontend_build() {
    if [[ -d "$FE_DIR" ]]; then
        log "Menyiapkan dan melakukan Build untuk Frontend..."

        if ! command -v node &>/dev/null || ! command -v npm &>/dev/null; then
            run_apt_update_once

            log "Menginstal Node.js dan npm..."

            curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
            apt install -y nodejs
        fi

        cd "$FE_DIR"

        if [[ -f "yarn.lock" ]]; then
            if ! command -v yarn &>/dev/null; then
                log "Menginstal Yarn secara global..."
                npm install -g yarn
            fi

            log "Menjalankan yarn install & yarn build..."

            yarn install
            yarn build
        else
            log "Menjalankan npm install & npm run build..."

            npm install
            npm run build
        fi

        cd - >/dev/null
    fi
}

# ==========================================
# BACKEND VENV
# ==========================================

setup_backend_venv() {
    if [[ -d "$BE_DIR" ]]; then
        log "Menyiapkan Python Virtual Environment untuk Backend..."

        if ! dpkg -l | grep -q python3-venv || ! command -v pip3 &>/dev/null; then
            run_apt_update_once

            log "Menginstal python3-pip dan python3-venv..."

            apt install -y python3-pip python3-venv
        fi

        cd "$BE_DIR"

        if [[ ! -d "venv" ]]; then
            log "Membuat folder venv baru..."
            python3 -m venv venv
        else
            log "Folder venv sudah ada."
        fi

        if [[ -f "requirements.txt" ]]; then
            log "Menginstal dependensi Python..."

            ./venv/bin/pip install --upgrade pip
            ./venv/bin/pip install -r requirements.txt
        else
            log "Peringatan: requirements.txt tidak ditemukan!"
        fi

        cd - >/dev/null
    fi
}

# ==========================================
# FRONTEND / BACKEND PROCESS
# ==========================================

clone_fe() {
    clone_or_update "$FE_DIR" "Frontend (lwi-fe)" "$FE_REPO"
    setup_frontend_build
}

clone_be() {
    clone_or_update "$BE_DIR" "Backend (lwi-be)" "$BE_REPO"
    setup_backend_venv
}

# ==========================================
# MENU
# ==========================================

run_menu() {
    echo "=========================================="
    echo "    SETUP CLONE REPOSITORY LWI FE & BE"
    echo "=========================================="
    echo "1) Clone / Update & Build Frontend (FE)"
    echo "2) Clone / Update & Setup Backend (BE)"
    echo "3) Clone / Update & Build Keduanya"
    echo "4) Cancel / Batal"
    echo "=========================================="

    read -rp "Pilih menu [1-4]: " MENU_CHOICE

    case "$MENU_CHOICE" in
        1)
            UPDATE_FE=1
            ;;
        2)
            UPDATE_BE=1
            ;;
        3)
            UPDATE_FE=1
            UPDATE_BE=1
            ;;
        4)
            log "Proses dibatalkan oleh pengguna."
            exit 0
            ;;
        *)
            err "Pilihan tidak valid!"
            ;;
    esac
}

# ==========================================
# EXECUTION
# ==========================================

if [[ $# -eq 0 ]]; then
    run_menu
fi

if [[ "$UPDATE_FE" -eq 1 ]]; then
    log "Memproses Frontend..."
    clone_fe
fi

if [[ "$UPDATE_BE" -eq 1 ]]; then
    log "Memproses Backend..."
    clone_be
fi

log "Semua proses selesai!"
