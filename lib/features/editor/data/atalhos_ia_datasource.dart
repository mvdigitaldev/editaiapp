import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/atalho_ia.dart';

/// Lê as edições prontas da tabela `atalhos_ia` (só os ativos, na ordem).
/// A última lista boa fica no aparelho para a galeria abrir sem internet.
class AtalhosIaDataSource {
  AtalhosIaDataSource(this._supabase);

  final SupabaseClient _supabase;
  static const _cacheKey = 'atalhos_ia_cache_v1';

  Future<List<AtalhoIa>> fetchActive() async {
    try {
      final rows = await _supabase
          .from('atalhos_ia')
          .select(AtalhoIa.selectColumns)
          .eq('active', true)
          .order('sort_order');
      final list = [for (final r in rows) AtalhoIa.fromRow(r)];
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode([for (final a in list) a.toRow()]),
      );
      return list;
    } catch (_) {
      return _cached();
    }
  }

  Future<List<AtalhoIa>> _cached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return const [];
      return [
        for (final r in jsonDecode(raw) as List)
          AtalhoIa.fromRow(Map<String, dynamic>.from(r as Map)),
      ];
    } catch (_) {
      return const [];
    }
  }
}

final atalhosIaDataSourceProvider = Provider<AtalhosIaDataSource>(
  (ref) => AtalhosIaDataSource(Supabase.instance.client),
);

final atalhosIaProvider = FutureProvider<List<AtalhoIa>>(
  (ref) => ref.watch(atalhosIaDataSourceProvider).fetchActive(),
);
