import 'package:material_ui/material_ui.dart';

import '../widgets/glass_popup.dart';

import '../services/club_community_api.dart';
import '../services/group_personal_api.dart';
import '../services/recruitment_api.dart';
import '../services/proximity/club_proximity_api.dart';
import 'club_community_panel.dart';
import 'club_proximity_feedback.dart';
import 'group_favorite_button.dart';

class ClubDetailScreen extends StatelessWidget {
  const ClubDetailScreen({
    super.key,
    required this.id,
    required this.recruitmentApi,
    this.showSchedule = false,
    this.showPastSchedule = false,
    this.showPublicProfile = false,
  });
  final int id;
  final RecruitmentApi recruitmentApi;
  final bool showSchedule, showPastSchedule, showPublicProfile;

  @override
  Widget build(BuildContext context) => ClubProximityFeedback(
    api: ClubProximityApi(recruitmentApi.transport, id),
    child: _buildDetail(context),
  );

  Widget _buildDetail(BuildContext context) => glassPopupPage(
    context,
    appBar: AppBar(
      title: const Text('동호회'),
      actions: [
        GroupFavoriteButton(
          transport: recruitmentApi.transport,
          target: FavoriteTarget.club,
          id: id,
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        shrinkWrap: isInGlassPopup(context),
        padding: const EdgeInsets.all(20),
        children: [
          ClubCommunityPanel(
            key: ValueKey(id),
            api: ClubCommunityApi(recruitmentApi.transport, id),
            recruitmentApi: recruitmentApi,
            showPublicProfile: showPublicProfile,
            showSchedule: showSchedule,
            showPastSchedule: showPastSchedule,
          ),
        ],
      ),
    ),
  );
}
