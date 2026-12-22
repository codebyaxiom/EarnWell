const { SqliteAdapter } = require('./sqliteAdapter');
const { PostgresAdapter } = require('./postgresAdapter');

/**
 * Factory implementing Dependency Inversion (DIP) so Express routes depend
 * strictly on the abstract repository interface rather than concrete DB drivers.
 */
function createRepository(config) {
  if (config.dbDriver === 'postgres') {
    return new PostgresAdapter({
      databaseUrl: config.databaseUrl,
    });
  }
  return new SqliteAdapter({
    sqlitePath: config.sqlitePath,
  });
}

module.exports = { createRepository };
