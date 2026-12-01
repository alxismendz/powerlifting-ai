# Reglas de R8 para la compilación release.
#
# androidx.work (2.7.0, dependencia transitiva) usa Room. Room crea las clases
# *_Impl por reflexión con su constructor sin argumentos. Con R8 9.1.31 la regla
# de Room conservaba la clase WorkDatabase_Impl pero eliminaba su constructor, y
# la app release se cerraba al abrirse (2026-12-01, Redmi 13):
#   Failed to create an instance of androidx.work.impl.WorkDatabase
-keep class * extends androidx.room.RoomDatabase { <init>(); }
