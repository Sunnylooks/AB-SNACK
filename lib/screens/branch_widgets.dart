import 'package:flutter/material.dart';

import '../services/inventory_api.dart';

final branchOptions = [
  for (final entry in branches.entries)
    DropdownMenuItem(value: entry.key, child: Text(entry.value)),
];

class BranchTitle extends StatelessWidget {
  const BranchTitle(this.title, this.api, {super.key});
  final String title;
  final InventoryApi api;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      Text(api.branchName, style: Theme.of(context).textTheme.labelMedium),
    ],
  );
}
