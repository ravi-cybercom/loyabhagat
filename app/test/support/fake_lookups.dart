import 'dart:typed_data';

import 'package:loya_bhagat/core/errors/app_exception.dart';
import 'package:loya_bhagat/core/lookups/lookups_models.dart';
import 'package:loya_bhagat/core/lookups/lookups_repository.dart';
import 'package:loya_bhagat/core/photo/photo_models.dart';

/// In-memory LookupsRepository. [canSeeCategory] decides whether a devotee's
/// category is sent at all, as the server does for admin-only data.
class FakeLookupsRepository implements LookupsRepository {
  FakeLookupsRepository() {
    for (final n in ['Good', 'Better', 'Best', 'Fresher']) {
      _categories.add(_cat('c${_categories.length + 1}', n, true));
    }
    for (final n in ['Temple Seva', 'Food Seva', 'Medical Seva']) {
      _seva.add(
        SevaType(
          id: 's${_seva.length + 1}',
          name: n,
          sortOrder: _seva.length + 1,
          isActive: true,
        ),
      );
    }
  }

  final calls = <String>[];
  final _categories = <Category>[];
  final _seva = <SevaType>[];
  final santList = <Sant>[];
  final santBranches = <String, List<SantBranch>>{};
  final assignments = <String, List<CategoryAssignment>>{};
  final devoteeSants = <String, List<DevoteeSant>>{};
  final devoteeSevas = <String, List<DevoteeSeva>>{};

  bool canSeeCategory = false;
  bool canChangeCategory = false;
  bool canEditLinks = false;
  AppException? failWith;
  int _next = 1;

  final _today = DateTime(2026, 12, 17);

  Category _cat(String id, String name, bool active, [int? count]) => Category(
    id: id,
    name: name,
    sortOrder: _categories.length + 1,
    isActive: active,
    devoteeCount: count ?? 0,
  );

  Future<void> _record(String call) async {
    calls.add(call);
    if (failWith != null) throw failWith!;
  }

  void addSant(String id, String name, {String? title, bool active = true}) =>
      santList.add(Sant(id: id, name: name, title: title, isActive: active));

  Sant _sant(String id) => santList.firstWhere((s) => s.id == id);

  void _replaceSant(Sant s) =>
      santList[santList.indexWhere((x) => x.id == s.id)] = s;

  Sant _copySant(
    Sant s, {
    String? title,
    String? name,
    String? nameGu,
    String? notes,
    bool? isActive,
    SantPhoto? photo,
    bool clearPhoto = false,
    List<SantBranch>? branches,
  }) => Sant(
    id: s.id,
    title: title ?? s.title,
    name: name ?? s.name,
    nameGu: nameGu ?? s.nameGu,
    notes: notes ?? s.notes,
    isActive: isActive ?? s.isActive,
    photo: clearPhoto ? null : (photo ?? s.photo),
    branches: branches ?? s.branches,
  );

  // Categories.
  @override
  Future<List<Category>> categories({bool includeInactive = false}) async {
    await _record('categories:$includeInactive');
    return [
      for (final c in _categories)
        if (includeInactive || c.isActive) c,
    ];
  }

  @override
  Future<void> createCategory({required String name, String? nameGu}) async {
    await _record('createCategory:$name');
    _categories.add(_cat('c${_categories.length + 1}', name, true));
  }

  @override
  Future<void> updateCategory(
    String id, {
    required String name,
    String? nameGu,
    required bool isActive,
  }) async {
    await _record('updateCategory:$id:$name:$isActive');
    final i = _categories.indexWhere((c) => c.id == id);
    final old = _categories[i];
    _categories[i] = Category(
      id: id,
      name: name,
      nameGu: nameGu,
      sortOrder: old.sortOrder,
      isActive: isActive,
      devoteeCount: old.devoteeCount,
    );
  }

  @override
  Future<void> reorderCategories(List<String> ids) async {
    await _record('reorder:${ids.join(',')}');
    final byId = {for (final c in _categories) c.id: c};
    _categories
      ..clear()
      ..addAll(ids.map((id) => byId[id]!));
  }

  @override
  Future<CategoryInfo?> devoteeCategory(String devoteeId) async {
    await _record('devoteeCategory:$devoteeId');
    if (!canSeeCategory) return null;
    final history = assignments[devoteeId] ?? const [];
    return CategoryInfo(
      current: history.where((a) => a.isOpen).firstOrNull,
      history: history,
      canChange: canChangeCategory,
    );
  }

  @override
  Future<void> setDevoteeCategory(
    String devoteeId,
    String? categoryId, {
    required String reason,
  }) async {
    await _record('setCategory:$devoteeId:$categoryId:$reason');
    final list = assignments.putIfAbsent(devoteeId, () => []);
    final open = list.indexWhere((a) => a.isOpen);
    if (open >= 0) {
      final o = list[open];
      list[open] = CategoryAssignment(
        id: o.id,
        categoryId: o.categoryId,
        name: o.name,
        validFrom: o.validFrom,
        validTo: _today,
        reason: o.reason,
        endReason: reason,
      );
    }
    if (categoryId != null) {
      final c = _categories.firstWhere((c) => c.id == categoryId);
      list.insert(
        0,
        CategoryAssignment(
          id: 'a${_next++}',
          categoryId: c.id,
          name: c.name,
          validFrom: _today,
          reason: reason,
        ),
      );
    }
  }

  // Sants.
  @override
  Future<List<Sant>> sants({bool includeInactive = false}) async {
    await _record('sants:$includeInactive');
    return [
      for (final s in santList)
        if (includeInactive || s.isActive) s,
    ];
  }

  @override
  Future<List<SantBranch>> santBranchHistory(String santId) async {
    await _record('santHistory:$santId');
    return santBranches[santId] ?? const [];
  }

  @override
  Future<String> createSant({
    String? title,
    required String name,
    String? nameGu,
    String? notes,
  }) async {
    await _record('createSant:$title:$name');
    final id = 'sant${_next++}';
    santList.add(
      Sant(
        id: id,
        title: title,
        name: name,
        nameGu: nameGu,
        notes: notes,
        isActive: true,
      ),
    );
    return id;
  }

  @override
  Future<void> updateSant(
    String id, {
    String? title,
    required String name,
    String? nameGu,
    String? notes,
    required bool isActive,
  }) async {
    await _record('updateSant:$id:$name:$isActive');
    _replaceSant(
      _copySant(
        _sant(id),
        title: title,
        name: name,
        nameGu: nameGu,
        notes: notes,
        isActive: isActive,
      ),
    );
  }

  @override
  Future<void> addSantBranch(String santId, String branchId) async {
    await _record('addSantBranch:$santId:$branchId');
    final link = SantBranch(
      id: 'sb${_next++}',
      branchId: branchId,
      name: 'Branch $branchId',
      validFrom: _today,
    );
    santBranches.putIfAbsent(santId, () => []).add(link);
    final s = _sant(santId);
    _replaceSant(_copySant(s, branches: [...s.branches, link]));
  }

  @override
  Future<void> endSantBranch(String santBranchId) async {
    await _record('endSantBranch:$santBranchId');
    for (final entry in santBranches.entries) {
      final i = entry.value.indexWhere((b) => b.id == santBranchId);
      if (i < 0) continue;
      final b = entry.value[i];
      entry.value[i] = SantBranch(
        id: b.id,
        branchId: b.branchId,
        name: b.name,
        validFrom: b.validFrom,
        validTo: _today,
      );
      final s = _sant(entry.key);
      _replaceSant(
        _copySant(
          s,
          branches: [
            for (final x in s.branches)
              if (x.id != santBranchId) x,
          ],
        ),
      );
    }
  }

  @override
  Future<Uint8List> santPhoto(String path) async => Uint8List(0);

  @override
  Future<void> uploadSantPhoto(String santId, PreparedPhoto photo) async {
    await _record('uploadSantPhoto:$santId');
    _replaceSant(
      _copySant(
        _sant(santId),
        photo: SantPhoto(path: '$santId/p.jpg', thumbPath: '$santId/p_t.jpg'),
      ),
    );
  }

  @override
  Future<void> removeSantPhoto(String santId) async {
    await _record('removeSantPhoto:$santId');
    _replaceSant(_copySant(_sant(santId), clearPhoto: true));
  }

  // Seva types.
  @override
  Future<List<SevaType>> sevaTypes({bool includeInactive = false}) async {
    await _record('sevaTypes:$includeInactive');
    return [
      for (final t in _seva)
        if (includeInactive || t.isActive) t,
    ];
  }

  @override
  Future<void> createSevaType({required String name, String? nameGu}) async {
    await _record('createSevaType:$name');
    _seva.add(
      SevaType(
        id: 's${_seva.length + 1}',
        name: name,
        nameGu: nameGu,
        sortOrder: _seva.length + 1,
        isActive: true,
      ),
    );
  }

  @override
  Future<void> updateSevaType(
    String id, {
    required String name,
    String? nameGu,
    required bool isActive,
  }) async {
    await _record('updateSevaType:$id:$name:$isActive');
    final i = _seva.indexWhere((t) => t.id == id);
    _seva[i] = SevaType(
      id: id,
      name: name,
      nameGu: nameGu,
      sortOrder: _seva[i].sortOrder,
      isActive: isActive,
    );
  }

  // A devotee's Sants and seva.
  @override
  Future<SantSevaInfo> devoteeSantSeva(String devoteeId) async {
    await _record('santSeva:$devoteeId');
    return SantSevaInfo(
      sants: devoteeSants[devoteeId] ?? const [],
      sevas: devoteeSevas[devoteeId] ?? const [],
      canEdit: canEditLinks,
    );
  }

  @override
  Future<void> addDevoteeSant(String devoteeId, String santId) async {
    await _record('addSant:$devoteeId:$santId');
    final s = _sant(santId);
    devoteeSants
        .putIfAbsent(devoteeId, () => [])
        .add(
          DevoteeSant(
            linkId: 'ds${_next++}',
            santId: s.id,
            title: s.title,
            name: s.name,
            isActive: s.isActive,
            validFrom: _today,
          ),
        );
  }

  @override
  Future<void> endDevoteeSant(String linkId, {required String reason}) async {
    await _record('endSant:$linkId:$reason');
    for (final list in devoteeSants.values) {
      final i = list.indexWhere((l) => l.linkId == linkId);
      if (i < 0) continue;
      final l = list[i];
      list[i] = DevoteeSant(
        linkId: l.linkId,
        santId: l.santId,
        title: l.title,
        name: l.name,
        isActive: l.isActive,
        validFrom: l.validFrom,
        validTo: _today,
        endReason: reason,
      );
    }
  }

  @override
  Future<void> addDevoteeSeva(
    String devoteeId,
    String sevaTypeId, {
    SevaLevel? level,
  }) async {
    await _record('addSeva:$devoteeId:$sevaTypeId:${level?.code}');
    final t = _seva.firstWhere((t) => t.id == sevaTypeId);
    devoteeSevas
        .putIfAbsent(devoteeId, () => [])
        .add(
          DevoteeSeva(
            linkId: 'dv${_next++}',
            sevaTypeId: t.id,
            name: t.name,
            level: level,
            validFrom: _today,
          ),
        );
  }

  DevoteeSeva _copySeva(
    DevoteeSeva l, {
    SevaLevel? level,
    bool keepLevel = true,
    DateTime? validTo,
    String? endReason,
  }) => DevoteeSeva(
    linkId: l.linkId,
    sevaTypeId: l.sevaTypeId,
    name: l.name,
    level: keepLevel ? l.level : level,
    validFrom: l.validFrom,
    validTo: validTo ?? l.validTo,
    endReason: endReason ?? l.endReason,
  );

  void _updateSeva(String linkId, DevoteeSeva Function(DevoteeSeva) f) {
    for (final list in devoteeSevas.values) {
      final i = list.indexWhere((l) => l.linkId == linkId);
      if (i >= 0) list[i] = f(list[i]);
    }
  }

  @override
  Future<void> setDevoteeSevaLevel(String linkId, SevaLevel? level) async {
    await _record('sevaLevel:$linkId:${level?.code}');
    _updateSeva(linkId, (l) => _copySeva(l, level: level, keepLevel: false));
  }

  @override
  Future<void> endDevoteeSeva(String linkId, {required String reason}) async {
    await _record('endSeva:$linkId:$reason');
    _updateSeva(
      linkId,
      (l) => _copySeva(l, validTo: _today, endReason: reason),
    );
  }
}
