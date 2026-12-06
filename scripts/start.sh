
#!/usr/bin/env bash
set -Eeuo pipefail

BACKEND_DIR="/opt/lwi-be"


# ==========================================
# APACHE
# ==========================================

start_apache() {
    echo "[INFO] Memeriksa layanan Apache..."

    if systemctl is-active --quiet apache2; then
        echo "[INFO] Apache sudah berjalan."
    else
        echo "[INFO] Menjalankan Apache..."
        sudo systemctl start apache2
        echo "[INFO] Apache berhasil dijalankan."
    fi
}


# ==========================================
# BACKEND
# ==========================================

start_backend() {
    echo "[INFO] Memeriksa layanan Backend Flask via PM2..."

    cd "$BACKEND_DIR"

    if pm2 describe "lwi-backend" > /dev/null 2>&1; then
        echo "[INFO] Menjalankan lwi-backend..."
        pm2 restart "lwi-backend"
    else
        echo "[INFO] Memulai lwi-backend..."
        pm2 start ecosystem.config.js --only lwi-backend
    fi

    echo "[INFO] Backend berhasil diproses."
}


# ==========================================
# SCANNER
# ==========================================

start_scanner() {
    echo "[INFO] Memeriksa status filesystem indexing..."

    cd "$BACKEND_DIR"

    INDEX_STATUS=$(
        venv/bin/python -c "
from services.search_index import ensure_database, get_connection

ensure_database()

with get_connection() as connection:
    row = connection.execute(
        \"SELECT value FROM index_state WHERE key = 'status'\"
    ).fetchone()

    print(row['value'] if row else 'not_started')
"
    )

    if [[ "$INDEX_STATUS" == "completed" ]]; then
        echo "[INFO] Filesystem indexing sudah selesai."
        echo "[INFO] Scanner tidak perlu dijalankan."
        return
    fi

    echo "[INFO] Index belum selesai. Memeriksa scanner..."

    if pm2 describe "lwi-scanner" > /dev/null 2>&1; then

        SCANNER_STATUS=$(pm2 jlist | node -e '
            let data = "";

            process.stdin.on("data", chunk => data += chunk);

            process.stdin.on("end", () => {
                const apps = JSON.parse(data);
                const app = apps.find(p => p.name === "lwi-scanner");

                console.log(app?.pm2_env?.status || "unknown");
            });
        ')

        if [[ "$SCANNER_STATUS" == "online" ]]; then
            echo "[INFO] Scanner sedang berjalan."
        else
            echo "[INFO] Menjalankan ulang scanner..."
            pm2 restart "lwi-scanner"
        fi

    else
        echo "[INFO] Memulai scanner..."
        pm2 start ecosystem.config.js --only lwi-scanner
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
        start_apache
    fi

    if [[ "$backend" == "true" ]]; then
        start_backend
    fi

    if [[ "$scanner" == "true" ]]; then
        start_scanner
    fi

    if [[ "$backend" == "true" || "$scanner" == "true" ]]; then
        save_pm2
    fi

    echo
    echo "[INFO] Semua layanan yang dipilih berhasil diproses!"
}


# ==========================================
# HELP
# ==========================================

show_help() {
    echo "LWI Service Manager"
    echo
    echo "Penggunaan:"
    echo "  lwi start [flags]"
    echo
    echo "Flags:"
    echo "  -a       Start Apache"
    echo "  -b       Start Backend Flask"
    echo "  -s       Periksa dan jalankan Scanner"
    echo "  -h       Tampilkan bantuan"
    echo
    echo "Tanpa flag:"
    echo "  lwi start            Jalankan semua layanan"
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
