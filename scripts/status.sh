
#!/usr/bin/env bash
set -Eeuo pipefail

BACKEND_DIR="/opt/lwi-be"


# ==========================================
# APACHE STATUS
# ==========================================

status_apache() {
    echo
    echo "========== APACHE =========="

    if systemctl is-active --quiet apache2; then
        echo "[RUNNING] Apache sedang berjalan."
    else
        echo "[STOPPED] Apache tidak berjalan."
    fi

    echo "Service : apache2"
    echo "Port    : 80 / 443"
}


# ==========================================
# BACKEND STATUS
# ==========================================

status_backend() {
    echo
    echo "========== BACKEND =========="

    if ! command -v pm2 &> /dev/null; then
        echo "[ERROR] PM2 tidak ditemukan."
        return
    fi

    if pm2 describe "lwi-backend" > /dev/null 2>&1; then
        local backend_status

        backend_status=$(pm2 jlist | node -e '
            let data = "";

            process.stdin.on("data", chunk => data += chunk);

            process.stdin.on("end", () => {
                const apps = JSON.parse(data);
                const app = apps.find(p => p.name === "lwi-backend");

                console.log(app?.pm2_env?.status || "unknown");
            });
        ')

        if [[ "$backend_status" == "online" ]]; then
            echo "[RUNNING] Backend Flask sedang berjalan."
        else
            echo "[STOPPED] Backend Flask tidak berjalan."
        fi

        echo "Status  : $backend_status"
    else
        echo "[NOT FOUND] Backend belum terdaftar di PM2."
    fi

    echo "Process : lwi-backend"
}


# ==========================================
# SCANNER STATUS
# ==========================================

status_scanner() {
    echo
    echo "========== FILESYSTEM SCANNER =========="

    cd "$BACKEND_DIR"

    if [[ ! -x "venv/bin/python" ]]; then
        echo "[ERROR] Python virtual environment tidak ditemukan."
        return
    fi

    local index_status

    if ! index_status=$(
        venv/bin/python -c "
from services.search_index import ensure_database, get_connection

ensure_database()

with get_connection() as connection:
    row = connection.execute(
        \"SELECT value FROM index_state WHERE key = 'status'\"
    ).fetchone()

    print(row['value'] if row else 'not_started')
" 2>/dev/null
    ); then
        echo "[ERROR] Gagal membaca status filesystem indexing."
        return
    fi

    local scanner_status="not_registered"

    if pm2 describe "lwi-scanner" > /dev/null 2>&1; then
        scanner_status=$(pm2 jlist | node -e '
            let data = "";

            process.stdin.on("data", chunk => data += chunk);

            process.stdin.on("end", () => {
                const apps = JSON.parse(data);
                const app = apps.find(p => p.name === "lwi-scanner");

                console.log(app?.pm2_env?.status || "unknown");
            });
        ')
    fi

    echo "Indexing : $index_status"
    echo "Scanner  : $scanner_status"

    if [[ "$index_status" == "completed" ]]; then
        echo "[COMPLETED] Filesystem indexing sudah selesai."
    elif [[ "$scanner_status" == "online" ]]; then
        echo "[RUNNING] Scanner sedang melakukan indexing."
    elif [[ "$scanner_status" == "not_registered" ]]; then
        echo "[NOT RUNNING] Scanner belum terdaftar di PM2."
    else
        echo "[STOPPED] Scanner tidak berjalan."
    fi
}


# ==========================================
# EXECUTION
# ==========================================

run_selected() {
    local apache="$1"
    local backend="$2"
    local scanner="$3"

    echo "=================================="
    echo "         LWI SERVICE STATUS"
    echo "=================================="

    if [[ "$apache" == "true" ]]; then
        status_apache
    fi

    if [[ "$backend" == "true" ]]; then
        status_backend
    fi

    if [[ "$scanner" == "true" ]]; then
        status_scanner
    fi

    echo
    echo "=================================="
    echo "[INFO] Pemeriksaan status selesai."
    echo "=================================="
}


# ==========================================
# HELP
# ==========================================

show_help() {
    echo "LWI Service Manager"
    echo
    echo "Penggunaan:"
    echo "  lwi status [flags]"
    echo
    echo "Flags:"
    echo "  -a       Status Apache"
    echo "  -b       Status Backend Flask"
    echo "  -s       Status Filesystem Scanner"
    echo "  -h       Tampilkan bantuan"
    echo
    echo "Tanpa flag:"
    echo "  lwi status           Tampilkan semua status"
}


# ==========================================
# ARGUMENT PARSER
# ==========================================

APACHE=false
BACKEND=false
SCANNER=false

if [[ $# -eq 0 ]]; then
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
