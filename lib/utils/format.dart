/// Format angka dan tanggal yang dipakai di banyak layar.
String formatRupiah(num value, {bool withSymbol = true}) {
  final negative = value < 0;
  final digits = value.abs().round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '${negative ? '-' : ''}${withSymbol ? 'Rp ' : ''}$buffer';
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

/// Tanggal dalam WIB (UTC+7), mis. "13 Des 2026 · 17:45 WIB".
String formatWib(DateTime? date) {
  if (date == null) return 'Waktu tidak diketahui';
  final d = date.toUtc().add(const Duration(hours: 7));
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${_months[d.month - 1]} ${d.year} · $hh:$mm WIB';
}

/// Label status yang ramah pengguna.
String statusLabel(String status) => switch (status.toUpperCase()) {
      'SUCCESS' || 'PAID' => 'Berhasil',
      'PENDING' => 'Menunggu',
      'CANCELLED' => 'Dibatalkan',
      'EXPIRED' => 'Kedaluwarsa',
      'FAILED' => 'Gagal',
      _ => status,
    };
