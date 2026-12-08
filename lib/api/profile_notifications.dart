import 'package:dio/dio.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/social/profile_notification.dart';

abstract final class ProfileNotifications {
  /// Null indicates a backend without the notification feed yet.
  static Future<List<ProfileNotification>?> recent(String profileId) async {
    try {
      final response = await BackendApi.dio.get(
        '${Api.ServerUrl}/social/notifications/${Uri.encodeComponent(profileId)}',
        options: Options(receiveTimeout: const Duration(seconds: 10)),
      );
      return (response.data['result'] as List)
          .whereType<Map>()
          .map(ProfileNotification.fromJson)
          .whereType<ProfileNotification>()
          .toList();
    } on DioException catch (error) {
      if (const {404, 501}.contains(error.response?.statusCode)) return null;
      rethrow;
    }
  }
}
