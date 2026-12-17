class UserModel {
  final String name;
  final int age;
  final double height; // см
  final double weight; // кг
  final String gender; // 'male' или 'female'

  const UserModel({
    this.name = 'Друг',
    required this.age,
    required this.height,
    required this.weight,
    required this.gender,
  });

  double get heightM => height / 100;

  double get bmi {
    if (heightM <= 0) return 0;
    return weight / (heightM * heightM);
  }

  String get genderLabel => gender == 'female' ? 'Женский' : 'Мужской';

  UserModel copyWith({
    String? name,
    int? age,
    double? height,
    double? weight,
    String? gender,
  }) {
    return UserModel(
      name: name ?? this.name,
      age: age ?? this.age,
      height: height ?? this.height,
      weight: weight ?? this.weight,
      gender: gender ?? this.gender,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'age': age,
        'height': height,
        'weight': weight,
        'gender': gender,
      };

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      name: (json['name'] as String?)?.trim().isNotEmpty == true
          ? json['name'] as String
          : 'Друг',
      age: (json['age'] as num?)?.toInt() ?? 30,
      height: (json['height'] as num?)?.toDouble() ?? 170,
      weight: (json['weight'] as num?)?.toDouble() ?? 65,
      gender: json['gender'] as String? ?? 'male',
    );
  }
}
