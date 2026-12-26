import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/activity_link_api.dart';
import '../services/group_venue.dart';
import '../services/recruitment_api.dart';
import '../widgets/glass_popup.dart';
import '../widgets/map_search_dialog.dart';
import 'group_venue_screen.dart';

class GroupVenueField extends StatelessWidget {
  const GroupVenueField({
    super.key,
    required this.controller,
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.search = const GroupVenueSearch(),
  });

  final TextEditingController controller;
  final String label;
  final GroupVenue? value;
  final ValueChanged<GroupVenue?> onChanged;
  final bool enabled;
  final GroupVenueSearch search;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      glassFormField(
        context,
        label: label,
        builder: (inlineLabel) => TextFormField(
          controller: controller,
          enabled: enabled,
          maxLength: 120,
          decoration: InputDecoration(labelText: inlineLabel),
          validator: (text) =>
              (text?.trim().isEmpty ?? true) ? '장소를 입력해 주세요.' : null,
          onChanged: (_) => onChanged(null),
        ),
      ),
      if (enabled)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.map_outlined),
              label: const Text('배드민턴장 검색'),
              onPressed: () async {
                final picked = await showDialog<Map<String, dynamic>>(
                  context: context,
                  builder: (_) => MapSearchDialog(
                    explicitSearch: true,
                    initialQuery: controller.text,
                    search: search.search,
                  ),
                );
                if (!context.mounted || picked == null) return;
                final venue = GroupVenue.parse(picked);
                if (venue == null ||
                    venue.name.length > 120 ||
                    venue.address.length > 300) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('장소 정보가 불완전합니다. 직접 입력하거나 다른 장소를 선택해 주세요.'),
                    ),
                  );
                  return;
                }
                controller.text = venue.name;
                onChanged(venue);
              },
            ),
          ),
        ),
      if (value case final venue?) ...[
        Text(venue.address, style: Theme.of(context).textTheme.bodySmall),
        if (enabled)
          TextButton(
            onPressed: () => onChanged(null),
            child: const Text('지도 연결 해제 (직접 입력)'),
          ),
      ],
    ],
  );
}

class GroupVenueLink extends StatelessWidget {
  const GroupVenueLink({super.key, required this.venue, this.api});
  final GroupVenue venue;

  /// 있으면 구장 리뷰와 이 장소의 공개 모임을 볼 수 있습니다.
  final RecruitmentApi? api;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(venue.address),
      TextButton.icon(
        icon: const Icon(Icons.map_outlined),
        label: const Text('지도 보기'),
        onPressed: () async {
          final url = Uri.parse(
            'https://map.kakao.com/link/map/${Uri.encodeComponent(venue.name)},${venue.latitude},${venue.longitude}',
          );
          try {
            if (await launchUrl(url, mode: LaunchMode.externalApplication)) {
              return;
            }
          } catch (_) {
            // Keep the saved address available even if no external app opens.
          }
          if (context.mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('지도를 열지 못했습니다.')));
          }
        },
      ),
      if (api case final api?)
        TextButton.icon(
          icon: const Icon(Icons.star_outline),
          label: const Text('구장 리뷰·모임'),
          onPressed: () => Navigator.of(context).push<void>(
            glassPopupRoute(
              context,
              builder: (_) =>
                  GroupVenueScreen(api: api, place: PlaceQuery.venue(venue)),
            ),
          ),
        ),
    ],
  );
}
