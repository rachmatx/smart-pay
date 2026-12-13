import 'dart:math';

import '../models/transaction.dart';
import 'api_client.dart';

/// Service untuk semua pemanggilan API pembayaran.
///
/// Semua HTTP call dikumpulkan di sini agar tidak ada logika jaringan
/// yang masuk ke dalam screen/UI. Server & API key diambil dari profil
/// aktif di pengaturan (lihat `AppSettings`).
class PaymentService {
  PaymentService({ApiClient? client}) : _api = client ?? ApiClient();

  final ApiClient _api;

  String _encode(String id) => Uri.encodeComponent(id.trim());

  /// Membuat transaksi baru di backend.
  ///
  /// Endpoint: POST /api/transactions
  /// Body: { amount, method, customer_ref }
  Future<TransactionModel> createTransaction({
    required double amount,
    required String method,
    String? customerRef,
  }) async {
    final ref = (customerRef == null || customerRef.trim().isEmpty)
        ? 'UJI-SMARTPAY-${DateTime.now().millisecondsSinceEpoch}'
        : customerRef.trim();
    final data = await _api.data(
      'POST',
      '/api/transactions',
      body: {'amount': amount.round(), 'method': method, 'customer_ref': ref},
      action: 'Membuat tagihan',
    );
    return TransactionModel.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Membuat tagihan uji (untuk mencoba alur bayar tanpa Sparkleen).
  Future<TransactionModel> createTestBill({
    required double amount,
    String method = 'QRIS',
  }) {
    final suffix = Random().nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return createTransaction(
      amount: amount,
      method: method,
      customerRef: 'UJI-SMARTPAY-${suffix.toUpperCase()}',
    );
  }

  /// Mencari target transfer bank (hanya prototype).
  ///
  /// Endpoint: POST /api/transactions/find-transfer-target
  Future<TransactionModel> findTransferTarget({
    required double amount,
    required String bankName,
    required String accountNumber,
  }) async {
    final data = await _api.data(
      'POST',
      '/api/transactions/find-transfer-target',
      body: {
        'amount': amount,
        'bank_name': bankName,
        'account_number': accountNumber,
      },
      action: 'Transfer',
    );
    return TransactionModel.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Memproses pembayaran untuk transaksi yang sudah ada.
  ///
  /// Endpoint: POST /api/transactions/:id/pay
  Future<TransactionModel> processPayment({
    required String transactionId,
  }) async {
    final data = await _api.data(
      'POST',
      '/api/transactions/${_encode(transactionId)}/pay',
      action: 'Pembayaran',
    );
    return TransactionModel.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Membatalkan tagihan yang masih menunggu.
  ///
  /// Endpoint: POST /api/transactions/:id/cancel
  Future<TransactionModel> cancelTransaction({
    required String transactionId,
  }) async {
    final data = await _api.data(
      'POST',
      '/api/transactions/${_encode(transactionId)}/cancel',
      action: 'Pembatalan',
    );
    return TransactionModel.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Mengecek status transaksi terkini.
  ///
  /// Endpoint: GET /api/transactions/:id/status
  Future<TransactionModel> checkStatus({
    required String transactionId,
  }) async {
    final data = await _api.data(
      'GET',
      '/api/transactions/${_encode(transactionId)}/status',
      action: 'Cek status',
    );
    return TransactionModel.fromJson(Map<String, dynamic>.from(data as Map));
  }

  /// Mengambil riwayat transaksi.
  ///
  /// Endpoint: GET /api/transactions?limit=&status=
  /// (server lama mengabaikan parameter dan mengembalikan 10 terbaru).
  Future<List<TransactionModel>> fetchTransactionHistory({
    int limit = 50,
    String? status,
  }) async {
    final data = await _api.data(
      'GET',
      '/api/transactions',
      query: {
        'limit': '$limit',
        if (status != null) 'status': status,
      },
      action: 'Mengambil riwayat',
    );
    final list = data is List ? data : const [];
    return list
        .whereType<Map>()
        .map((json) => TransactionModel.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }
}
