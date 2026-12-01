import 'package:flutter/material.dart';

import '../../../core/art/art_subject.dart';
import '../../../core/ui/ui.dart';

const creativeSubjects = ['素描', '色彩', '速写', '美术常识'];

class CreativeSubjectSelect extends StatelessWidget {
  const CreativeSubjectSelect({
    required this.value,
    required this.onChanged,
    super.key,
  });
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => AppSelect<String>(
    value: value,
    onChanged: onChanged,
    options: [
      for (final name in creativeSubjects)
        AppSelectOption(
          value: name,
          label: ArtSubject.tryParse(name)?.label ?? name,
        ),
    ],
  );
}
