-- =============================================================================
-- M1 · System roles and permission catalogue
-- Mirrors the permission matrix in docs/01-planning-report.md section 8.
-- This is reference data every environment needs, so it lives in a migration
-- (not seed.sql). Admins can add custom roles later; system roles cannot be
-- deleted.
-- =============================================================================

insert into core.permission (code, module, description) values
  -- devotees
  ('devotee.read',                     'devotees',   'View devotee records within scope'),
  ('devotee.create',                   'devotees',   'Add devotee records within scope'),
  ('devotee.update',                   'devotees',   'Edit devotee records within scope'),
  ('devotee.archive',                  'devotees',   'Archive (soft delete) devotee records'),
  ('devotee.erase',                    'devotees',   'Permanently erase personal data on a legal request'),
  ('devotee.merge',                    'devotees',   'Merge duplicate devotee records'),
  ('devotee.life_status.update',       'lifecycle',  'Mark a devotee deceased or restore'),
  ('devotee.association_status.read',  'lifecycle',  'See the admin-only association status'),
  ('devotee.association_status.update','lifecycle',  'Change the admin-only association status'),
  ('admin_note.read',                  'lifecycle',  'Read admin notes'),
  ('admin_note.write',                 'lifecycle',  'Write admin notes'),
  -- photos and locations
  ('photo.view_male',                  'privacy',    'View photographs of male devotees'),
  ('photo.view_female',                'privacy',    'View photographs of female devotees'),
  ('photo.manage',                     'privacy',    'Upload or replace devotee photographs'),
  ('location.view_coordinates',        'privacy',    'See residential coordinates'),
  ('map.view',                         'map',        'Open the devotee map'),
  -- organization
  ('branch.manage',                    'organization','Create and edit branches and coverage'),
  ('geography.manage',                 'organization','Maintain the geography tree'),
  ('sant.manage',                      'organization','Manage Sadhu/Sant records'),
  ('seva.manage',                      'organization','Manage seva types'),
  ('category.read',                    'organization','See devotee categories'),
  ('category.manage',                  'organization','Manage categories and assign them'),
  ('relationship_type.manage',         'organization','Manage relationship types'),
  -- family
  ('family.read',                      'family',     'View families within scope'),
  ('family.manage',                    'family',     'Manage families and relationships within scope'),
  -- workflow
  ('registration.review',              'workflow',   'Approve, reject or correct registrations within scope'),
  ('change_request.review',            'workflow',   'Review devotee change requests within scope'),
  ('import.run',                       'workflow',   'Run bulk imports'),
  ('dashboard.view',                   'workflow',   'Open the dashboard (limited to scope)'),
  -- self service (devotee role)
  ('self.read',                        'self',       'View own record'),
  ('self.request_change',              'self',       'Submit changes to own record for approval'),
  ('self.family.read',                 'self',       'View verified family members (limited fields)'),
  -- administration
  ('user.manage',                      'admin',      'Manage users, roles and geographic scopes'),
  ('role.manage',                      'admin',      'Manage roles and permissions'),
  ('audit.read',                       'admin',      'View activity logs'),
  ('settings.manage',                  'admin',      'Manage application settings');

insert into core.role (code, name, description, is_system) values
  ('admin',            'Admin',            'Full application access',                                         true),
  ('restricted_admin', 'Restricted Admin', 'Most administrative operations; cannot view female photographs', true),
  ('editor',           'Editor',           'Adds and edits devotees within assigned geography',              true),
  ('devotee',          'Devotee',          'Own record and verified family only',                            true);

-- Admin: everything.
insert into core.role_permission (role_id, permission_code)
select r.id, p.code from core.role r cross join core.permission p
where r.code = 'admin';

-- Restricted Admin: everything except female photos, user/role management,
-- audit log, settings and legal erasure.
insert into core.role_permission (role_id, permission_code)
select r.id, p.code from core.role r cross join core.permission p
where r.code = 'restricted_admin'
  and p.code not in ('photo.view_female', 'user.manage', 'role.manage',
                     'audit.read', 'settings.manage', 'devotee.erase');

-- Editor: day-to-day work within scope. Optional extras (association status,
-- admin notes, map, approvals, archive, import) are granted per user.
insert into core.role_permission (role_id, permission_code)
select r.id, p.code from core.role r cross join core.permission p
where r.code = 'editor'
  and p.code in ('devotee.read', 'devotee.create', 'devotee.update',
                 'photo.view_male', 'photo.view_female', 'photo.manage',
                 'family.read', 'family.manage', 'dashboard.view');

-- Devotee: self service only.
insert into core.role_permission (role_id, permission_code)
select r.id, p.code from core.role r cross join core.permission p
where r.code = 'devotee'
  and p.code in ('self.read', 'self.request_change', 'self.family.read');

-- System roles cannot be deleted or renamed.
create or replace function core.tg_protect_system_role()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' and old.is_system then
    raise exception 'system role % cannot be deleted', old.code;
  end if;
  if tg_op = 'UPDATE' and old.is_system and (new.code <> old.code or not new.is_system) then
    raise exception 'system role % cannot be renamed', old.code;
  end if;
  return coalesce(new, old);
end;
$$;

create trigger role_protect_system
  before update or delete on core.role
  for each row execute function core.tg_protect_system_role();
