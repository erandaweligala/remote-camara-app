enum MemberRole {
  parent('PARENT', 'Parent'),
  coParent('CO_PARENT', 'Co-parent'),
  childProfile('CHILD_PROFILE', 'Child');

  const MemberRole(this.wireName, this.label);
  final String wireName;
  final String label;

  static MemberRole fromWire(String v) =>
      values.firstWhere((r) => r.wireName == v, orElse: () => MemberRole.childProfile);
}

class FamilySummary {
  const FamilySummary({required this.id, required this.name});

  factory FamilySummary.fromJson(Map<String, dynamic> json) =>
      FamilySummary(id: json['id'] as String, name: json['name'] as String);

  final String id;
  final String name;
}

class FamilyMember {
  const FamilyMember({required this.id, required this.displayName, required this.role});

  factory FamilyMember.fromJson(Map<String, dynamic> json) => FamilyMember(
    id: json['id'] as String,
    displayName: json['displayName'] as String,
    role: MemberRole.fromWire(json['role'] as String),
  );

  final String id;
  final String displayName;
  final MemberRole role;
}

class Family {
  const Family({required this.id, required this.name, required this.members});

  factory Family.fromJson(Map<String, dynamic> json) => Family(
    id: json['id'] as String,
    name: json['name'] as String,
    members: (json['members'] as List? ?? const [])
        .map((m) => FamilyMember.fromJson(m as Map<String, dynamic>))
        .toList(),
  );

  final String id;
  final String name;
  final List<FamilyMember> members;

  List<FamilyMember> get guardians => members.where((m) => m.role != MemberRole.childProfile).toList();
  List<FamilyMember> get children => members.where((m) => m.role == MemberRole.childProfile).toList();
}
