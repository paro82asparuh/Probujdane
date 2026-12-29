package com.grigorov.asparuh.probujdane;

import android.app.Activity;
import android.app.Application;
import android.content.Context;
import android.database.Cursor;
import android.database.SQLException;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;
import android.util.Log;
import android.database.DatabaseUtils;
import java.util.ArrayList;

import java.io.File;

/**
 * Created by agr on 30/11/2019.
 */

public class playlistsDBhelper extends SQLiteOpenHelper {

    private static Context contextFromConstructor;
    static final int DATABASE_VERSION = 2;

    SQLiteDatabase db;

    public playlistsDBhelper(Context context) {
        super(context, new File(context.getExternalFilesDir(null),
                        "playlists_sqlite.db").getAbsolutePath(),
                null, DATABASE_VERSION);
        contextFromConstructor = context;
        db = this.getReadableDatabase();
    }

    @Override
    public void onCreate(SQLiteDatabase db) {
        try {
            db.execSQL("CREATE TABLE table1 ( " +
                    " ID VARCHAR(32000), Name VARCHAR(32000), Songs VARCHAR(32000), PlayType VARCHAR(32000) " +
                    " );"
            );
        } catch (SQLException mSQLException) {
            Log.e("Loginerror", "getproductData >>" + mSQLException.toString());
        }
        try {
            db.execSQL("INSERT INTO table1 (ID, Name, Songs, PlayType) VALUES ("+
                    "'1', "+
                    "'"+contextFromConstructor.getResources().getString(R.string.panevritmia_string)+"', "+
                    "'150 151 152 153 154 155 156 157 158 159 160 161 162 163 164 165 166 167 168 169 170'"+", "+
                    "'1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1'"+
                    ");"
            );
        } catch (SQLException mSQLException) {
            Log.e("Loginerror", "getproductData >>" + mSQLException.toString());
        }
        try {
            db.execSQL("INSERT INTO table1 (ID, Name, Songs, PlayType) VALUES ("+
                    "'2', "+
                    "'"+contextFromConstructor.getResources().getString(R.string.panevritmia_intrumental_string)+"', "+
                    "'150 151 152 153 154 155 156 157 158 159 160 161 162 163 164 165 166 167 168 169 170'"+", "+
                    "'2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2 2'"+
                    ");"
            );
        } catch (SQLException mSQLException) {
            Log.e("Loginerror", "getproductData >>" + mSQLException.toString());
        }
        createUniquePlaylistIndex(db);
    }

    @Override
    public void onUpgrade(SQLiteDatabase db,
                          int oldVersion, int newVersion) {
        if (oldVersion < 2) {
            upgradePlaylistIDs(db);
        }
    }

    static String getNextPlaylistID(SQLiteDatabase db) {

        long nextID = DatabaseUtils.longForQuery(
                db,
                "SELECT COALESCE(MAX(CAST(ID AS INTEGER)), 2) + 1 "
                        + "FROM table1;",
                null
        );

        nextID = Math.max(3L, nextID);

        if (nextID > Integer.MAX_VALUE) {
            throw new IllegalStateException(
                    "Playlist ID limit reached"
            );
        }

        return Long.toString(nextID);
    }

    static void createUniquePlaylistIndex(SQLiteDatabase db) {
        try {
            db.execSQL(
                    "CREATE UNIQUE INDEX IF NOT EXISTS "
                            + "idx_playlists_id ON table1 (ID);"
            );
        } catch (SQLException e) {
            Log.e("PlaylistDB",
                    "Failed to create unique playlist index", e);
            throw e;
        }
    }

    static void upgradePlaylistIDs(SQLiteDatabase db) {
        ArrayList<Long> rowsToRepair = new ArrayList<>();
        try (Cursor rs = db.rawQuery(
                "SELECT rowid FROM table1 "
                        + "WHERE ID IS NULL OR rowid NOT IN "
                        + "(SELECT MIN(rowid) FROM table1 "
                        + "GROUP BY ID) "
                        + "ORDER BY rowid;",
                null)) {

            while (rs.moveToNext()) {
                rowsToRepair.add(rs.getLong(0));
            }
        }
        for (long rowID : rowsToRepair) {
            String newPlaylistID = getNextPlaylistID(db);
            db.execSQL(
                    "UPDATE table1 SET ID = ? WHERE rowid = ?;",
                    new Object[] { newPlaylistID, rowID }
            );
        }
        createUniquePlaylistIndex(db);
    }

    public Cursor getAll () {
        Cursor res=null;
        try {
            res = db.rawQuery("SELECT ID, Name, Songs, PlayType FROM table1 " +
                            "ORDER BY CAST(ID AS int) ASC" +
                            ";"
                    , null);
        } catch (SQLException mSQLException) {
            Log.e("Loginerror", "getproductData >>" + mSQLException.toString());
        }
        return res;
    }

    public Cursor getPlaylist (String playlistID) {
        Cursor res =  db.rawQuery(  "SELECT Name, Songs, PlayType " +
                        "FROM table1 WHERE " +
                        "ID='"+playlistID+"' " +
                        //"ORDER BY CAST(ID AS int) ASC" +
                        ";"
                , null );
        return res;
    }

    @Override
    public synchronized void close () {
        super.close();
        if (db != null) {
            db.close();
        }
    }

}
