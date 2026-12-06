
#!/usr/bin/env bash
set -Eeuo pipefail

# ==========================================
# APACHE
# ==========================================

stop_apache() {
    echo "[INFO] Menghentikan Apache..."

    if systemctl is-active --quiet apache2; then
        sudo systemctl stop apache2
        echo "[INFO] Apache berhasil dihentikan."
    else
        echo "[INFO] Apache sudah berhenti."
    fi
}


# ==========================================
# BACKEND
# ==========================================

stop_backend() {
    echo "[INFO] Menghentikan Backend Flask via PM2..."

    if pm2 describe "lwi-backend" > /dev/null 2>&1; then
        pm2 stop "lwi-backend"
        echo "[INFO] Backend berhasil dihentikan."
    else
        echo "[INFO] Backend belum terdaftar di PM2."
    fi
}


# ==========================================
# SCANNER
# ==========================================

stop_scanner() {
    echo "[INFO] Menghentikan Filesystem Scanner..."

    if pm2 describe "lwi-scanner" > /dev/null 2>&1; then
        pm2 stop "lwi-scanner"
        echo "[INFO] Scanner berhasil dihentikan."
    else
        echo "[INFO] Scanner belum terdaftar di PM2."
    fi
}


# ==========================================
# PM2 SAVE
# ==========================================

save_pm2() {
    echo "[INFO] Menyimpan konfigurasi PM2..."
    pm2 save
}


# ==========================================
# EXECUTION
# ==========================================

run_selected() {
    local apache="$1"
    local backend="$2"
    local scanner="$3"

    if [[ "$apache" == "true" ]]; then
        stop_apache
    fi

    if [[ "$backend" == "true" ]]; then
        stop_backend
    fi

    if [[ "$scanner" == "true" ]]; then
        stop_scanner
    fi

    if [[ "$backend" == "true" || "$scanner" == "true" ]]; then
        save_pm2
    fi

    echo
    echo "[INFO] Semua layanan yang dipilih berhasil dihentikan!"
}


# ==========================================
# HELP
# ==========================================

show_help() {
    echo "LWI Service Manager"
    echo
    echo "Penggunaan:"
    echo "  lwi stop [flags]"
    echo
    echo "Flags:"
    echo "  -a       Stop Apache"
    echo "  -b       Stop Backend Flask"
    echo "  -s       Stop Filesystem Scanner"
    echo "  -h       Tampilkan bantuan"
    echo
    echo "Tanpa flag:"
    echo "  lwi stop             Hentikan semua layanan"
}


# ==========================================
# ARGUMENT PARSER
# ==========================================

APACHE=false
BACKEND=false
SCANNER=false

if [[ $# -eq 0 ]]; then
    # Tanpa flag = semua layanan
    APACHE=true
    BACKEND=true
    SCANNER=true
else
    for arg in "$@"; do
        case "$arg" in
            -h|--help)
                show_help
                exit 0
                ;;
            -*)
                flags="${arg#-}"

                if [[ -z "$flags" ]]; then
                    echo "[ERROR] Flag kosong tidak valid."
                    exit 1
                fi

                for ((i = 0; i < ${#flags}; i++)); do
                    case "${flags:$i:1}" in
                        a)
                            APACHE=true
                            ;;
                        b)
                            BACKEND=true
                            ;;
                        s)
                            SCANNER=true
                            ;;
                        *)
                            echo "[ERROR] Flag tidak dikenal: -${flags:$i:1}"
                            echo
                            show_help
                            exit 1
                            ;;
                    esac
                done
                ;;
            *)
                echo "[ERROR] Argumen tidak valid: $arg"
                echo
                show_help
                exit 1
                ;;
        esac
    done
fi


# ==========================================
# RUN
# ==========================================

run_selected "$APACHE" "$BACKEND" "$SCANNER"
