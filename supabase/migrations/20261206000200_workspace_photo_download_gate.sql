-- Private photos are served by the identity-checking Edge Function.
-- Direct authenticated Storage GETs may return a cached response after leave.
drop policy smartcouple_workspace_photo_read on storage.objects;
drop policy smartcouple_profile_photo_access on storage.objects;
