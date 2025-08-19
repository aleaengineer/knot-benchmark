#!/bin/bash

# Script Benchmark KNOT Resolver
# Oleh: Bang Ale
# Deskripsi: Menguji performa KNOT Resolver dengan ribuan query DNS

# Konfigurasi
TARGET_DNS="127.0.0.1"             # IP KNOT Resolver
QUERY_FILE="queries.txt"           # File berisi daftar query
ITERATIONS=1000                    # Jumlah iterasi benchmark
THREADS=4                          # Jumlah thread paralel
TIMEOUT=2                          # Timeout dalam detik
OUTPUT_FILE="benchmark_results.csv" # File output hasil
STATS_FILE="benchmark_stats.txt"    # File statistik

# Fungsi untuk generate query acak jika file tidak ada
generate_queries() {
    echo "Membuat daftar query acak..."
    domains=(
        "google.com" "youtube.com" "facebook.com" "baidu.com" "wikipedia.org"
        "reddit.com" "yahoo.com" "amazon.com" "twitter.com" "instagram.com"
        "linkedin.com" "netflix.com" "microsoft.com" "apple.com" "ubuntu.com"
    )
    for i in {1..1000}; do
        rand=$((RANDOM % ${#domains[@]}))
        echo "${domains[$rand]}" >> "$QUERY_FILE"
    done
}

# Cek apakah file query ada, jika tidak buat
if [ ! -f "$QUERY_FILE" ]; then
    generate_queries
fi

# Header output CSV
echo "timestamp,query,time_ns,rcode" > "$OUTPUT_FILE"

# Fungsi benchmark dengan drill
run_benchmark() {
    local query="$1"
    local start_time=$(date +%s%N)
    
    # Eksekusi query DNS menggunakan drill
    result=$(drill @$TARGET_DNS "$query" A +timeout=$TIMEOUT +tries=1 2>&1)
    
    local end_time=$(date +%s%N)
    local elapsed=$((end_time - start_time))
    local rcode=$(echo "$result" | grep -o "rcode: [A-Za-z]*" | cut -d' ' -f2)
    
    echo "$(date +%Y-%m-%dT%H:%M:%S),$query,$elapsed,${rcode:-TIMEOUT}" >> "$OUTPUT_FILE"
}

export -f run_benchmark
export TARGET_DNS TIMEOUT OUTPUT_FILE

echo "Memulai benchmark KNOT Resolver..."
echo "• Target: $TARGET_DNS"
echo "• Iterasi: $ITERATIONS"
echo "• Thread: $THREADS"
echo "• Timeout: ${TIMEOUT}s"

# Eksekusi benchmark paralel
cat "$QUERY_FILE" | head -n $ITERATIONS | parallel -j $THREADS run_benchmark

# Analisis statistik
echo "Menganalisis hasil benchmark..."

# Hitung statistik
total_queries=$(wc -l < "$OUTPUT_FILE")
successful_queries=$(grep -v "TIMEOUT" "$OUTPUT_FILE" | wc -l)
timeout_queries=$((total_queries - successful_queries - 1))  # Kurangi header

# Ekstrak waktu respons
times=($(tail -n +2 "$OUTPUT_FILE" | cut -d, -f3))

# Hitung min, max, avg
min_time=$(printf "%s\n" "${times[@]}" | sort -n | head -1)
max_time=$(printf "%s\n" "${times[@]}" | sort -n | tail -1)
avg_time=$(echo "${times[@]}" | tr ' ' '\n' | awk '{sum+=$1} END {print sum/NR}')

# Konversi nanodetik ke milidetik
min_time_ms=$(echo "scale=3; $min_time/1000000" | bc)
max_time_ms=$(echo "scale=3; $max_time/1000000" | bc)
avg_time_ms=$(echo "scale=3; $avg_time/1000000" | bc)

# Hitung persentase timeout
timeout_percent=$(echo "scale=2; ($timeout_queries/$ITERATIONS)*100" | bc)

# Tulis statistik ke file
cat > "$STATS_FILE" <<EOF
===== STATISTIK BENCHMARK KNOT RESOLVER =====
Tanggal: $(date)
Target DNS: $TARGET_DNS
Total Query: $ITERATIONS
Thread: $THREADS

[WAKTU RESPONS]
Rata-rata: ${avg_time_ms} ms
Minimum: ${min_time_ms} ms
Maksimum: ${max_time_ms} ms

[STATUS QUERY]
Berhasil: $successful_queries ($((successful_queries*100/ITERATIONS))%)
Timeout: $timeout_queries (${timeout_percent}%)

[PERCENTIL]
P50: $(echo "${times[@]}" | tr ' ' '\n' | sort -n | awk '{all[NR] = $0} END {print all[int(NR*0.5)]/1000000}') ms
P90: $(echo "${times[@]}" | tr ' ' '\n' | sort -n | awk '{all[NR] = $0} END {print all[int(NR*0.9)]/1000000}') ms
P95: $(echo "${times[@]}" | tr ' ' '\n' | sort -n | awk '{all[NR] = $0} END {print all[int(NR*0.95)]/1000000}') ms
P99: $(echo "${times[@]}" | tr ' ' '\n' | sort -n | awk '{all[NR] = $0} END {print all[int(NR*0.99)]/1000000}') ms
EOF

# Tampilkan statistik
echo
cat "$STATS_FILE"
echo
echo "Benchmark selesai! Hasil lengkap:"
echo "- Data mentah: $OUTPUT_FILE"
echo "- Statistik: $STATS_FILE"
