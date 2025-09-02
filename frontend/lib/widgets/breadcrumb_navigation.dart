import 'package:flutter/material.dart';

class BreadcrumbNavigation extends StatelessWidget {
  final List<String> pathSegments;
  final Function(List<String>) onNavigate;

  const BreadcrumbNavigation({
    Key? key,
    required this.pathSegments,
    required this.onNavigate,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        border: Border(
          bottom: BorderSide(color: Colors.grey[300]!),
        ),
      ),
      child: Row(
        children: [
          // Home button
          InkWell(
            onTap: () => onNavigate([]),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: pathSegments.isEmpty ? Colors.blue[100] : null,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.home,
                    size: 20,
                    color: pathSegments.isEmpty ? Colors.blue[700] : Colors.grey[600],
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Root',
                    style: TextStyle(
                      color: pathSegments.isEmpty ? Colors.blue[700] : Colors.grey[600],
                      fontWeight: pathSegments.isEmpty ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          ),
          
          // Path segments
          ...pathSegments.asMap().entries.map((entry) {
            final index = entry.key;
            final segment = entry.value;
            final isLast = index == pathSegments.length - 1;
            final segmentsUpToHere = pathSegments.sublist(0, index + 1);
            
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: Colors.grey[500],
                ),
                InkWell(
                  onTap: isLast ? null : () => onNavigate(segmentsUpToHere),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: isLast ? Colors.blue[100] : null,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      segment,
                      style: TextStyle(
                        color: isLast ? Colors.blue[700] : Colors.grey[700],
                        fontWeight: isLast ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              ],
            );
          }).toList(),
        ],
      ),
    );
  }
}
