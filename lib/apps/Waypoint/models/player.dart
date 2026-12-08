class Player {
  String name;

  int zitchDogScore;
  int slugBugScore;
  int roadToiletScore;
  int nameThatTuneScore;
  int artistScore;
  int triviaScore;

  int get totalScore {
    return zitchDogScore +
        (slugBugScore * 2) +
        (roadToiletScore * 10) +
        nameThatTuneScore +
        artistScore +
        triviaScore;
  }

  Player({
    required this.name,
    this.zitchDogScore = 0,
    this.slugBugScore = 0,
    this.roadToiletScore = 0,
    this.nameThatTuneScore = 0,
    this.artistScore = 0,
    this.triviaScore = 0,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'zitchDogScore': zitchDogScore,
      'slugBugScore': slugBugScore,
      'roadToiletScore': roadToiletScore,
      'nameThatTuneScore': nameThatTuneScore,
      'artistScore': artistScore,
      'triviaScore': triviaScore,
    };
  }

  factory Player.fromJson(Map<String, dynamic> json) {
    return Player(
      name: json['name'],
      zitchDogScore: json['zitchDogScore'] ?? 0,
      slugBugScore: json['slugBugScore'] ?? 0,
      roadToiletScore: json['roadToiletScore'] ?? 0,
      nameThatTuneScore: json['nameThatTuneScore'] ?? 0,
      artistScore: json['artistScore'] ?? 0,
      triviaScore: json['triviaScore'] ?? 0,
    );
  }
}