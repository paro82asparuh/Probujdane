package bg.uzunov.probujdane.di

import android.content.Context
import androidx.room.Room
import bg.uzunov.probujdane.data.db.UserDatabase
import bg.uzunov.probujdane.data.db.UserDao
import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.components.SingletonComponent
import javax.inject.Singleton

@Module
@InstallIn(SingletonComponent::class)
object AppModule {

    @Provides
    @Singleton
    fun provideUserDatabase(@ApplicationContext context: Context): UserDatabase =
        Room.databaseBuilder(context, UserDatabase::class.java, "userdata_sqlite.db")
            .build()

    @Provides
    fun provideUserDao(db: UserDatabase): UserDao = db.userDao()
}
