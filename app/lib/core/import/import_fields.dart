/// The fields a spreadsheet column can feed, in the order the mapping screen
/// shows them. The codes match core.import_fields() on the server.
enum ImportFieldGroup { names, personal, contact, branch, home, native }

class ImportField {
  const ImportField(
    this.code,
    this.group, {
    this.required = false,
    this.guesses = const [],
  });

  final String code;
  final ImportFieldGroup group;

  /// Must be mapped (branch can instead use one branch for every row).
  final bool required;

  /// Heading words that point to this field, lower case, for the first guess.
  final List<String> guesses;
}

const importFields = <ImportField>[
  ImportField(
    'first_name',
    ImportFieldGroup.names,
    required: true,
    guesses: ['first name', 'firstname', 'first', 'name', 'given name', 'નામ'],
  ),
  ImportField(
    'middle_name',
    ImportFieldGroup.names,
    guesses: ['middle name', 'middle', 'middlename'],
  ),
  ImportField(
    'surname',
    ImportFieldGroup.names,
    required: true,
    guesses: ['surname', 'last name', 'lastname', 'family name', 'અટક'],
  ),
  ImportField(
    'father_name',
    ImportFieldGroup.names,
    guesses: [
      "father's name",
      'father name',
      'father',
      'fathers name',
      'પિતાનું નામ',
      'પિતા',
    ],
  ),
  ImportField(
    'first_name_gu',
    ImportFieldGroup.names,
    guesses: [
      'first name (gujarati)',
      'first name gujarati',
      'gujarati first name',
    ],
  ),
  ImportField(
    'middle_name_gu',
    ImportFieldGroup.names,
    guesses: ['middle name (gujarati)', 'middle name gujarati'],
  ),
  ImportField(
    'surname_gu',
    ImportFieldGroup.names,
    guesses: ['surname (gujarati)', 'surname gujarati', 'gujarati surname'],
  ),
  ImportField(
    'gender',
    ImportFieldGroup.personal,
    required: true,
    guesses: ['gender', 'sex', 'm/f', 'જાતિ'],
  ),
  ImportField(
    'date_of_birth',
    ImportFieldGroup.personal,
    guesses: [
      'date of birth',
      'dob',
      'birth date',
      'birthdate',
      'birthday',
      'જન્મ તારીખ',
    ],
  ),
  ImportField(
    'blood_group',
    ImportFieldGroup.personal,
    guesses: ['blood group', 'blood', 'blood type'],
  ),
  ImportField(
    'education',
    ImportFieldGroup.personal,
    guesses: ['education', 'qualification', 'શિક્ષણ'],
  ),
  ImportField(
    'occupation',
    ImportFieldGroup.personal,
    guesses: ['occupation', 'profession', 'job', 'business', 'વ્યવસાય'],
  ),
  ImportField(
    'joined_sansthan_on',
    ImportFieldGroup.personal,
    guesses: ['joined', 'joining date', 'joined on', 'joined sansthan'],
  ),
  ImportField(
    'notes',
    ImportFieldGroup.personal,
    guesses: ['notes', 'note', 'remarks', 'remark', 'comments'],
  ),
  ImportField(
    'mobile',
    ImportFieldGroup.contact,
    guesses: [
      'mobile',
      'mobile number',
      'mobile no',
      'phone',
      'phone number',
      'contact',
      'મોબાઇલ',
    ],
  ),
  ImportField(
    'mobile_is_whatsapp',
    ImportFieldGroup.contact,
    guesses: ['whatsapp', 'is whatsapp', 'on whatsapp'],
  ),
  ImportField(
    'other_mobile',
    ImportFieldGroup.contact,
    guesses: [
      'other mobile',
      'alternate mobile',
      'mobile 2',
      'second mobile',
      'alternate phone',
    ],
  ),
  ImportField(
    'landline',
    ImportFieldGroup.contact,
    guesses: ['landline', 'telephone', 'home phone'],
  ),
  ImportField(
    'email',
    ImportFieldGroup.contact,
    guesses: ['email', 'e-mail', 'email address', 'mail'],
  ),
  ImportField(
    'branch',
    ImportFieldGroup.branch,
    required: true,
    guesses: ['branch', 'branch code', 'branch name', 'mandir', 'શાખા'],
  ),
  ImportField(
    'home_address',
    ImportFieldGroup.home,
    guesses: [
      'address',
      'home address',
      'full address',
      'residential address',
      'સરનામું',
    ],
  ),
  ImportField(
    'home_landmark',
    ImportFieldGroup.home,
    guesses: ['landmark', 'near'],
  ),
  ImportField(
    'home_postal_code',
    ImportFieldGroup.home,
    guesses: ['pin', 'pincode', 'pin code', 'postal code', 'zip', 'postcode'],
  ),
  ImportField(
    'home_ownership',
    ImportFieldGroup.home,
    guesses: [
      'ownership',
      'house ownership',
      'owned or rented',
      'own/rent',
      'house',
    ],
  ),
  ImportField(
    'home_country',
    ImportFieldGroup.home,
    guesses: ['country', 'દેશ'],
  ),
  ImportField('home_state', ImportFieldGroup.home, guesses: ['state', 'રાજ્ય']),
  ImportField(
    'home_district',
    ImportFieldGroup.home,
    guesses: ['district', 'જિલ્લો'],
  ),
  ImportField(
    'home_city',
    ImportFieldGroup.home,
    guesses: ['city', 'village', 'city/village', 'town', 'શહેર', 'ગામ'],
  ),
  ImportField(
    'home_area',
    ImportFieldGroup.home,
    guesses: ['area', 'locality', 'society', 'વિસ્તાર'],
  ),
  ImportField(
    'native_address',
    ImportFieldGroup.native,
    guesses: ['native address', 'permanent address', 'vatan address'],
  ),
  ImportField(
    'native_postal_code',
    ImportFieldGroup.native,
    guesses: ['native pin', 'native pincode', 'permanent pin'],
  ),
  ImportField(
    'native_ownership',
    ImportFieldGroup.native,
    guesses: ['native ownership'],
  ),
  ImportField(
    'native_country',
    ImportFieldGroup.native,
    guesses: ['native country'],
  ),
  ImportField(
    'native_state',
    ImportFieldGroup.native,
    guesses: ['native state'],
  ),
  ImportField(
    'native_district',
    ImportFieldGroup.native,
    guesses: ['native district'],
  ),
  ImportField(
    'native_city',
    ImportFieldGroup.native,
    guesses: [
      'native',
      'native place',
      'native village',
      'native city',
      'vatan',
      'વતન',
    ],
  ),
  ImportField('native_area', ImportFieldGroup.native, guesses: ['native area']),
];

String _clean(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[_\-.:*]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// A first guess at the mapping from the file's headings: each heading goes
/// to at most one field, exact matches first.
Map<String, String> guessMapping(List<String> headers) {
  final result = <String, String>{};
  final used = <String>{};
  final cleaned = {for (final h in headers) h: _clean(h)};
  for (final f in importFields) {
    for (final h in headers) {
      if (used.contains(h)) continue;
      if (f.guesses.contains(cleaned[h]) ||
          cleaned[h] == f.code.replaceAll('_', ' ')) {
        result[f.code] = h;
        used.add(h);
        break;
      }
    }
  }
  return result;
}

/// The required fields the mapping still lacks. Branch is satisfied by
/// [hasDefaultBranch].
List<String> missingRequired(
  Map<String, String> mapping, {
  required bool hasDefaultBranch,
}) => [
  for (final f in importFields)
    if (f.required &&
        !mapping.containsKey(f.code) &&
        !(f.code == 'branch' && hasDefaultBranch))
      f.code,
];

/// Keep only mapped headings the file has.
Map<String, String> fitMapping(
  Map<String, String> mapping,
  List<String> headers,
) => {
  for (final e in mapping.entries)
    if (headers.contains(e.value) && importFields.any((f) => f.code == e.key))
      e.key: e.value,
};
