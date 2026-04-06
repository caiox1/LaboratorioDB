CREATE LOGIN habache WITH PASSWORD = 'habache12345';
go
use sistema_bancario;
go
create user habache for login habache
go
alter role db_datareader add member habache
go
alter role db_datawriter add member habache
go
grant execute to habache
go
alter role db_owner add member habache
go
EXEC xp_readerrorlog;
go
SELECT name, type_desc, is_disabled 
FROM sys.sql_logins 
WHERE name = 'habache';