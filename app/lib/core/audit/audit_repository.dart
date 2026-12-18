import 'audit_models.dart';

/// The activity log (ADM-09) and a devotee's history (DEV-12). The database
/// decides which entries the user may see.
abstract interface class AuditRepository {
  Future<AuditPage> list(AuditFilters filters, {int? beforeId});

  Future<AuditPage> devoteeHistory(String devoteeId, {int? beforeId});
}
