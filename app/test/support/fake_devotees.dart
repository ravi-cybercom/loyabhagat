import 'dart:convert';

import 'package:loya_bhagat/core/devotee/devotee_models.dart';
import 'package:loya_bhagat/core/devotee/devotee_search.dart';
import 'package:loya_bhagat/core/devotee/devotee_repository.dart';
import 'package:loya_bhagat/core/errors/app_exception.dart';

/// In-memory DevoteeRepository. Two branches; the user may use both.
class FakeDevoteeRepository implements DevoteeRepository {
  FakeDevoteeRepository({int count = 0}) {
    for (var i = 1; i <= count; i++) {
      add(
        'd$i',
        'Devotee$i',
        'Patel',
        mobile: '+9198765${i.toString().padLeft(5, '0')}',
      );
    }
  }

  final details = <String, DevoteeDetail>{};
  final calls = <String>[];
  final branches = const [
    BranchOption('b1', 'AMD-01', 'Ahmedabad Central', 'અમદાવાદ સેન્ટ્રલ'),
    BranchOption('b2', 'SRT-01', 'Surat', null),
  ];
  DevoteeDraft? lastSaved;
  bool canEdit = true;
  bool canArchive = false;
  AppException? failWith;
  int _next = 100;

  /// Saved filter sets, newest last.
  final saved = <SavedFilter>[];

  /// The filters of the last find call.
  DevoteeFilters? lastFilters;

  void add(
    String id,
    String first,
    String surname, {
    String? mobile,
    String gender = 'male',
    String branchId = 'b1',
  }) {
    final b = branches.firstWhere((x) => x.id == branchId);
    final assignment = BranchAssignment(
      branchId: b.id,
      code: b.code,
      name: b.name,
      nameGu: b.nameGu,
      validFrom: DateTime(2020),
      reason: 'Added',
    );
    details[id] = DevoteeDetail(
      id: id,
      code: 'LB-${id.padLeft(6, '0')}',
      fullName: '$first $surname',
      personal: DevoteeDraft(
        firstName: first,
        surname: surname,
        gender: gender,
        contacts: [
          if (mobile != null)
            Contact(
              type: ContactType.mobile,
              value: mobile,
              isPrimary: true,
              isWhatsapp: true,
            ),
        ],
      ),
      branch: assignment,
      branchHistory: [assignment],
      canEdit: canEdit,
      canArchive: canArchive,
    );
  }

  /// Used by the fake lifecycle repository.
  void setLifeStatus(String id, String status) =>
      details[id] = _with(details[id]!, lifeStatus: status);

  Future<void> _record(String call) async {
    calls.add(call);
    if (failWith != null) throw failWith!;
  }

  DevoteeDetail _with(
    DevoteeDetail d, {
    DevoteeDraft? personal,
    String? recordStatus,
    String? lifeStatus,
    BranchAssignment? branch,
    List<BranchAssignment>? history,
  }) {
    final p = personal ?? d.personal;
    return DevoteeDetail(
      id: d.id,
      code: d.code,
      fullName: [
        p.firstName,
        p.middleName,
        p.surname,
      ].whereType<String>().where((s) => s.isNotEmpty).join(' '),
      personal: p,
      recordStatus: recordStatus ?? d.recordStatus,
      lifeStatus: lifeStatus ?? d.lifeStatus,
      branch: branch ?? d.branch,
      branchHistory: history ?? d.branchHistory,
      canEdit: canEdit,
      canArchive: canArchive,
    );
  }

  @override
  Future<DevoteeFindPage> find(
    DevoteeFilters filters, {
    Map<String, dynamic>? after,
    int limit = 50,
  }) async {
    lastFilters = filters;
    final start = (after?['i'] as int?) ?? 0;
    await _record('find:${jsonEncode(filters.toJson())}:$start');
    final q = filters.query.trim().toLowerCase();
    final all = [
      for (final d in details.values)
        if ((filters.archived || !d.isArchived) &&
            (filters.life == LifeFilter.any ||
                d.lifeStatus == filters.life.code) &&
            (filters.gender == null || d.personal.gender == filters.gender) &&
            (filters.branchIds.isEmpty ||
                filters.branchIds.contains(d.branch?.branchId)) &&
            (q.isEmpty ||
                d.fullName.toLowerCase().contains(q) ||
                d.code.toLowerCase().contains(q)))
          DevoteeSummary(
            id: d.id,
            code: d.code,
            fullName: d.fullName,
            gender: d.personal.gender ?? 'male',
            branchName: d.branch?.name,
            primaryMobile: d.personal.contacts
                .where((c) => c.isPrimary)
                .map((c) => c.value)
                .firstOrNull,
            recordStatus: d.recordStatus,
            lifeStatus: d.lifeStatus,
          ),
    ];
    final page = all.skip(start).take(limit).toList();
    final end = start + page.length;
    return DevoteeFindPage(
      page,
      next: end < all.length ? {'i': end} : null,
      total: after == null ? all.length : null,
    );
  }

  @override
  Future<List<SavedFilter>> savedFilters() async {
    await _record('savedFilters');
    return List.of(saved);
  }

  @override
  Future<String> saveFilter(
    String name,
    DevoteeFilters filters, {
    String? id,
  }) async {
    await _record('saveFilter:$name:${jsonEncode(filters.toJson())}');
    final clash = saved.any(
      (f) => f.name.toLowerCase() == name.toLowerCase() && f.id != id,
    );
    if (clash) {
      throw const AppException(
        'You already have a saved filter with that name.',
        code: '23505',
      );
    }
    final newId = id ?? 'sf${_next++}';
    saved
      ..removeWhere((f) => f.id == newId)
      ..add(SavedFilter(id: newId, name: name, filters: filters));
    return newId;
  }

  @override
  Future<void> deleteSavedFilter(String id) async {
    await _record('deleteSavedFilter:$id');
    saved.removeWhere((f) => f.id == id);
  }

  @override
  Future<DevoteePage> search({
    String query = '',
    String? branchId,
    bool includeDeceased = false,
    bool includeArchived = false,
    int limit = 50,
    int offset = 0,
  }) async {
    await _record('search:$query:$offset');
    final q = query.toLowerCase();
    final all = [
      for (final d in details.values)
        if ((includeArchived || !d.isArchived) &&
            (includeDeceased || d.lifeStatus != 'deceased') &&
            (q.isEmpty ||
                d.fullName.toLowerCase().contains(q) ||
                d.code.toLowerCase().contains(q)))
          DevoteeSummary(
            id: d.id,
            code: d.code,
            fullName: d.fullName,
            gender: d.personal.gender ?? 'male',
            branchName: d.branch?.name,
            primaryMobile: d.personal.contacts
                .where((c) => c.isPrimary)
                .map((c) => c.value)
                .firstOrNull,
            recordStatus: d.recordStatus,
            lifeStatus: d.lifeStatus,
          ),
    ];
    return DevoteePage(all.skip(offset).take(limit).toList(), all.length);
  }

  @override
  Future<DevoteeDetail> get(String id) async {
    await _record('get:$id');
    final d = details[id];
    if (d == null) throw const AppException('devotee not found', code: 'P0002');
    return _with(d);
  }

  @override
  Future<String> create(DevoteeDraft draft) async {
    await _record('create');
    lastSaved = draft;
    final id = 'n${_next++}';
    add(id, draft.firstName, draft.surname, branchId: draft.branchId!);
    details[id] = _with(details[id]!, personal: draft);
    return id;
  }

  @override
  Future<void> update(String id, DevoteeDraft draft) async {
    await _record('update:$id');
    lastSaved = draft;
    details[id] = _with(details[id]!, personal: draft);
  }

  @override
  Future<void> changeBranch(
    String id, {
    required String branchId,
    required String reason,
    DateTime? from,
  }) async {
    await _record('branch:$id:$branchId:$reason');
    final d = details[id]!;
    final b = branches.firstWhere((x) => x.id == branchId);
    final start = from ?? DateTime(2026, 12, 17);
    final old = d.branch!;
    final closed = BranchAssignment(
      branchId: old.branchId,
      code: old.code,
      name: old.name,
      nameGu: old.nameGu,
      validFrom: old.validFrom,
      validTo: start,
      reason: old.reason,
    );
    final now = BranchAssignment(
      branchId: b.id,
      code: b.code,
      name: b.name,
      nameGu: b.nameGu,
      validFrom: start,
      reason: reason,
    );
    details[id] = _with(d, branch: now, history: [now, closed]);
  }

  @override
  Future<void> archive(String id, String reason) async {
    await _record('archive:$id:$reason');
    details[id] = _with(details[id]!, recordStatus: 'archived');
  }

  @override
  Future<void> restore(String id) async {
    await _record('restore:$id');
    details[id] = _with(details[id]!, recordStatus: 'active');
  }

  @override
  Future<List<LanguageOption>> languages() async => const [
    LanguageOption('gu', 'Gujarati', 'ગુજરાતી'),
    LanguageOption('hi', 'Hindi', 'હિન્દી'),
    LanguageOption('en', 'English', 'અંગ્રેજી'),
  ];

  @override
  Future<List<BranchOption>> myBranches() async => branches;
}
