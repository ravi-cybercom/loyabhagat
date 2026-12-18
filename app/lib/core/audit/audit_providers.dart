import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'audit_repository.dart';
import 'supabase_audit_repository.dart';

final auditRepositoryProvider = Provider<AuditRepository>(
  (ref) => SupabaseAuditRepository(Supabase.instance.client),
);
