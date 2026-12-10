import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/camera_filter_def.dart';
import '../domain/camera_filters_bundled.dart';
import '../domain/editai_grade.dart';

/// Filtros da câmera criados pelo Fabiano (tabela `camera_filters`).
///
/// Todo mundo lê; só admin cria, edita e apaga (regras no banco).
/// A última lista boa fica guardada no aparelho para abrir sem internet.
class CameraFiltersDataSource {
  CameraFiltersDataSource(this._supabase);

  final SupabaseClient _supabase;
  static const _cacheKey = 'camera_filters_cache_v1';

  /// Filtros ativos, na ordem. Sem internet: cache; sem cache: os de fábrica.
  Future<List<CameraFilterDef>> fetchActive() async {
    try {
      final rows = await _supabase
          .from('camera_filters')
          .select('id, name, params, sort_order, active')
          .eq('active', true)
          .order('sort_order')
          .order('created_at');
      final list = [for (final r in rows) CameraFilterDef.fromRow(r)];
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode([for (final f in list) f.toRow()]),
      );
      return list;
    } catch (_) {
      return _cached();
    }
  }

  /// Todos (inclusive os escondidos), para o editor do admin.
  Future<List<CameraFilterDef>> fetchAllForAdmin() async {
    final rows = await _supabase
        .from('camera_filters')
        .select('id, name, params, sort_order, active')
        .order('sort_order')
        .order('created_at');
    return [for (final r in rows) CameraFilterDef.fromRow(r)];
  }

  /// Cria (id nulo) ou atualiza. Devolve o filtro salvo.
  Future<CameraFilterDef> save({
    String? id,
    required String name,
    required EditaiGrade grade,
    int? sortOrder,
    bool active = true,
  }) async {
    final data = <String, dynamic>{
      'name': name.trim(),
      'params': grade.toJson(),
      'active': active,
      if (sortOrder != null) 'sort_order': sortOrder,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    final row = id == null
        ? await _supabase
            .from('camera_filters')
            .insert({
              ...data,
              'created_by': _supabase.auth.currentUser?.id,
            })
            .select()
            .single()
        : await _supabase
            .from('camera_filters')
            .update(data)
            .eq('id', id)
            .select()
            .single();
    return CameraFilterDef.fromRow(row);
  }

  Future<void> delete(String id) =>
      _supabase.from('camera_filters').delete().eq('id', id);

  /// Grava a nova ordem (posição na lista = sort_order).
  Future<void> reorder(List<String> ids) async {
    for (var i = 0; i < ids.length; i++) {
      await _supabase
          .from('camera_filters')
          .update({'sort_order': (i + 1) * 10}).eq('id', ids[i]);
    }
  }

  Future<List<CameraFilterDef>> _cached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw != null) {
        final list = jsonDecode(raw) as List;
        return [
          for (final r in list)
            CameraFilterDef.fromRow(Map<String, dynamic>.from(r as Map)),
        ];
      }
    } catch (_) {}
    return bundledCameraFilters;
  }
}
