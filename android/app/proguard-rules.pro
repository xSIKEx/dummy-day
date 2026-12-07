# Release builds shrink code with R8. These classes are created by reflection, so R8 can't see they're used.

# WorkManager (pulled in by Google Mobile Ads) builds its Room database by name: WorkDatabase_Impl.
# Without these rules the app crashes on launch: "Failed to create an instance of androidx.work.impl.WorkDatabase".
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.** { *; }
-keep class androidx.room.** { *; }
-dontwarn androidx.room.paging.**

# Google Mobile Ads and Play services.
-keep class com.google.android.gms.ads.** { *; }
-keep class com.google.android.ump.** { *; }
