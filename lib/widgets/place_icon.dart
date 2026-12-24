// place_icon.dart — 내 장소 이름에 맞는 그림(웹 placeIcon). 정해 둔 이름이 아니면 핀.
import 'package:flutter/material.dart';

import '../services/i18n.dart';

IconData placeIcon(String name) => switch (name) {
  _ when name == t('pl_n_home') => Icons.home_outlined,
  _ when name == t('pl_n_work') => Icons.work_outline_rounded,
  _ when name == t('pl_n_school') => Icons.school_outlined,
  _ => Icons.place_outlined,
};
