# Room 2.2.5 constructs WorkManager's generated database by reflection.
-keep class androidx.work.impl.WorkDatabase_Impl {
    public <init>();
}
