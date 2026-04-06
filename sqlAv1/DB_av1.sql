create database sistema_bancario;
GO
use sistema_bancario;
GO
-- Tabela AGENCIAS
CREATE TABLE AGENCIA (
    ID INT IDENTITY(1,1) PRIMARY KEY,
    CODIGO VARCHAR(100) UNIQUE,
    NOME VARCHAR(100),
    INSTITUICAO VARCHAR(100),
    CEP VARCHAR(10),
    CIDADE VARCHAR(100),
    LOGRADOURO VARCHAR(200),
    NUMERO VARCHAR(10)
);


-- Tabela CLIENTE
CREATE TABLE CLIENTE (
    CPF VARCHAR(14) PRIMARY KEY,
    NOME VARCHAR(150),
    SENHA VARCHAR(100),
    DT_PRIMEIRA_CONTA DATE
);
GO
-- Tabela CONTA
CREATE TABLE CONTA (
    ID INT IDENTITY(1,1) PRIMARY KEY,
    CODIGO VARCHAR(100),
    TIPO VARCHAR(20),
    VALOR DECIMAL(15,2),
    DT_ABERTURA DATE,
    ATIVO CHAR(1),
    ID_AGENCIA INT,
    CONSTRAINT FK_CONTA_AGENCIA FOREIGN KEY (ID_AGENCIA) REFERENCES AGENCIA(ID)
);
GO
-- Tabela CLIENTE_CONTA
CREATE TABLE CLIENTE_CONTA (
    ID INT IDENTITY(1,1) PRIMARY KEY,
    ID_CLI VARCHAR(14),
    ID_CONTA INT,
    CONSTRAINT FK_CLIENTE_CONTA_CLIENTE FOREIGN KEY (ID_CLI) REFERENCES CLIENTE(CPF),
    CONSTRAINT FK_CLIENTE_CONTA_CONTA FOREIGN KEY (ID_CONTA) REFERENCES CONTA(ID)
);
GO
-- Tabela POUPANCA
CREATE TABLE POUPANCA (
    ID_CONTA INT PRIMARY KEY,
    RENDIMENTO DECIMAL(5,2),
    DT_ANIVERSARIO DATE,
    CONSTRAINT FK_POUPANCA_CONTA FOREIGN KEY (ID_CONTA) REFERENCES CONTA(ID)
);

-- Tabela CORRENTE
CREATE TABLE CORRENTE (
    ID_CONTA INT PRIMARY KEY,
    LIMITE_CREDITO DECIMAL(15,2),
    CONSTRAINT FK_CORRENTE_CONTA FOREIGN KEY (ID_CONTA) REFERENCES CONTA(ID)
);

-- PROCEDURES E AFINS TA AQUI EMBAIXO Ó ------------------------

CREATE FUNCTION CALCULAR_DV(@ra VARCHAR(50)) 
RETURNS INT
AS
BEGIN
    DECLARE @soma INT = 0;
    DECLARE @i INT = 1;
    DECLARE @digito CHAR(1);
    
    WHILE @i <= LEN(@ra)
    BEGIN
        SET @digito = SUBSTRING(@ra, @i, 1);
        IF @digito LIKE '[0-9]'
        BEGIN
            SET @soma = @soma + CAST(@digito AS INT);
        END
        SET @i = @i + 1;
    END
    
    RETURN FLOOR(@soma % 5);
END

CREATE OR ALTER FUNCTION GERAR_CODIGO_CONTA(
    @codigo_agencia VARCHAR(20),
    @cpf_titular VARCHAR(14),
    @cpf_companheiro VARCHAR(14) = NULL
) 
RETURNS VARCHAR(50)
AS
BEGIN
    DECLARE @codigo_base VARCHAR(50);
    DECLARE @ultimos_digitos VARCHAR(6);
    DECLARE @dv INT;
    
    -- Pegar os 3 últimos dígitos do CPF do titular (removendo caracteres não numéricos)
    SET @ultimos_digitos = RIGHT(REPLACE(REPLACE(@cpf_titular, '.', ''), '-', ''), 3);
    
    -- Se tiver companheiro, concatenar os 3 últimos dígitos do CPF dele
    IF @cpf_companheiro IS NOT NULL AND @cpf_companheiro != ''
    BEGIN
        SET @ultimos_digitos = @ultimos_digitos + 
            RIGHT(REPLACE(REPLACE(@cpf_companheiro, '.', ''), '-', ''), 3);
    END
    
    -- Gerar código base: CÓDIGO DA AGÊNCIA + últimos dígitos dos CPFs
    SET @codigo_base = @codigo_agencia + @ultimos_digitos;
    
    -- Calcular dígito verificador (soma dos dígitos do código base)
    SET @dv = dbo.CALCULAR_DV(@codigo_base);
    
    -- Retornar código completo
    RETURN @codigo_base + '-' + CAST(@dv AS VARCHAR);
END

CREATE OR ALTER PROCEDURE INSERIR_CLIENTE_CONTA
    @cpf VARCHAR(14),
    @nome VARCHAR(150),
    @senha VARCHAR(100),
    @dt_primeira_conta DATE,
    @tipo_conta VARCHAR(20),
    @id_agencia INT
AS
BEGIN
    SET NOCOUNT ON;
    
    DECLARE @id_conta INT;
    DECLARE @codigo_conta VARCHAR(50);
    DECLARE @codigo_agencia VARCHAR(20);
    DECLARE @data_atual DATE = GETDATE();
    DECLARE @num_digitos INT;
    DECLARE @i INT;
    DECLARE @caractere CHAR(1);
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Validar senha (pelo menos 8 caracteres)
        IF LEN(@senha) < 8
            THROW 40028922, 'A senha deve ter pelo menos 8 caracteres', 1;
        
        -- Contar dígitos numéricos na senha
        SET @num_digitos = 0;
        SET @i = 1;
        WHILE @i <= LEN(@senha)
        BEGIN
            SET @caractere = SUBSTRING(@senha, @i, 1);
            IF @caractere LIKE '[0-9]'
                SET @num_digitos = @num_digitos + 1;
            SET @i = @i + 1;
        END
        IF @num_digitos < 3
            THROW 50002, 'A senha deve conter pelo menos 3 caracteres numéricos', 1;
        
        -- Inserir cliente
        INSERT INTO CLIENTE (CPF, NOME, SENHA, DT_PRIMEIRA_CONTA)
        VALUES (@cpf, @nome, @senha, @dt_primeira_conta);
        
        -- Buscar o código da agência (string)
        SELECT @codigo_agencia = CODIGO FROM AGENCIA WHERE ID = @id_agencia;
        IF @codigo_agencia IS NULL
            THROW 50015, 'Agência não encontrada', 1;
        
        -- Gerar código da conta (apenas titular)
        SET @codigo_conta = dbo.GERAR_CODIGO_CONTA(@codigo_agencia, @cpf, NULL);
        
        -- Inserir conta com o código gerado
        INSERT INTO CONTA (TIPO, VALOR, DT_ABERTURA, ATIVO, ID_AGENCIA, CODIGO)
        VALUES (@tipo_conta, 0, @dt_primeira_conta, 'S', @id_agencia, @codigo_conta);
        
        SET @id_conta = SCOPE_IDENTITY();
        
        -- Inserir relacionamento cliente-conta
        INSERT INTO CLIENTE_CONTA (ID_CLI, ID_CONTA) VALUES (@cpf, @id_conta);
        
        -- Inserir na tabela específica do tipo de conta
        IF @tipo_conta = 'POUPANCA'
        BEGIN
            INSERT INTO POUPANCA (ID_CONTA, RENDIMENTO, DT_ANIVERSARIO)
            VALUES (@id_conta, 1.00, DATEADD(DAY, (10 - DAY(@dt_primeira_conta)), @dt_primeira_conta));
        END
        ELSE IF @tipo_conta = 'CORRENTE'
        BEGIN
            INSERT INTO CORRENTE (ID_CONTA, LIMITE_CREDITO) VALUES (@id_conta, 500.00);
        END
        
        COMMIT TRANSACTION;
        
        -- Retornar o código gerado
        SELECT @codigo_conta AS CODIGO_CONTA_GERADO;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END

CREATE OR ALTER PROCEDURE INCLUIR_COMPANHEIRO
    @cpf_titular VARCHAR(14),
    @senha_titular VARCHAR(100),
    @cpf_companheiro VARCHAR(14),
    @id_conta INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @saldo DECIMAL(15,2);
    DECLARE @dt_abertura DATE;
    DECLARE @data_atual DATE = CAST(GETDATE() AS DATE);
    DECLARE @senha_valida VARCHAR(100);
    DECLARE @codigo_conta VARCHAR(50);
    DECLARE @diferenca_dias INT;
    DECLARE @id_agencia INT;
    DECLARE @codigo_agencia VARCHAR(20);

    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Validar login do titular
        SELECT @senha_valida = SENHA FROM CLIENTE WHERE CPF = @cpf_titular;
        IF @senha_valida IS NULL OR @senha_valida != @senha_titular
            THROW 50003, 'Login ou senha do titular inválidos', 1;
        
        -- Obter saldo, data de abertura e id_agencia da conta
        SELECT @saldo = VALOR, @dt_abertura = CAST(DT_ABERTURA AS DATE), @id_agencia = ID_AGENCIA
        FROM CONTA WHERE ID = @id_conta;
        
        -- Calcular diferença em dias
        SET @diferenca_dias = DATEDIFF(day, @dt_abertura, @data_atual);
        
        -- Regra: só permite incluir companheiro se saldo > 0 OU se a conta foi criada hoje
        IF @saldo <= 0 AND @diferenca_dias != 0
        BEGIN
            DECLARE @msg NVARCHAR(200) = 'Não é permitido incluir companheiro em conta com saldo ' + 
                                         CAST(@saldo AS VARCHAR) + ' e data de abertura ' + 
                                         CAST(@dt_abertura AS VARCHAR) + ' (hoje é ' + 
                                         CAST(@data_atual AS VARCHAR) + '). Diferença: ' + 
                                         CAST(@diferenca_dias AS VARCHAR) + ' dias.';
            THROW 50004, @msg, 1;
        END
        
        -- Verificar se o companheiro já existe como cliente
        IF NOT EXISTS (SELECT 1 FROM CLIENTE WHERE CPF = @cpf_companheiro)
            THROW 50013, 'CPF do companheiro não está cadastrado como cliente', 1;
        
        -- Verificar se o companheiro já não está associado a esta conta
        IF EXISTS (SELECT 1 FROM CLIENTE_CONTA WHERE ID_CLI = @cpf_companheiro AND ID_CONTA = @id_conta)
            THROW 50014, 'Este cliente já é companheiro desta conta', 1;
        
        -- Inserir relacionamento
        INSERT INTO CLIENTE_CONTA (ID_CLI, ID_CONTA) VALUES (@cpf_companheiro, @id_conta);
        
        -- Buscar o código da agência
        SELECT @codigo_agencia = CODIGO FROM AGENCIA WHERE ID = @id_agencia;
        
        -- Gerar novo código da conta com os dois CPFs
        SET @codigo_conta = dbo.GERAR_CODIGO_CONTA(@codigo_agencia, @cpf_titular, @cpf_companheiro);
        
        -- Atualizar o código da conta na tabela CONTA
        UPDATE CONTA SET CODIGO = @codigo_conta WHERE ID = @id_conta;
        
        COMMIT TRANSACTION;
        SELECT @codigo_conta AS NOVO_CODIGO_CONTA;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END

CREATE PROCEDURE ATUALIZAR_DADOS_CONTA
    @id_conta INT,
    @cpf_cliente VARCHAR(14),
    @senha_cliente VARCHAR(100),
    @novo_saldo DECIMAL(15,2) = NULL,
    @novo_limite_credito DECIMAL(15,2) = NULL,
    @novo_rendimento DECIMAL(5,2) = NULL,
    @nova_senha VARCHAR(100) = NULL

AS
BEGIN
    SET NOCOUNT ON;
    
    DECLARE @senha_valida VARCHAR(100);
    DECLARE @tipo_conta VARCHAR(20);
    DECLARE @num_digitos INT;
    DECLARE @i INT;
    DECLARE @caractere CHAR(1);
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Validar login do cliente
        SELECT @senha_valida = SENHA 
        FROM CLIENTE 
        WHERE CPF = @cpf_cliente;
        
        IF @senha_valida IS NULL OR @senha_valida != @senha_cliente
        BEGIN
            THROW 50007, 'Login ou senha inválidos', 1;
        END
        
        -- Verificar se o cliente é titular da conta
        IF NOT EXISTS (SELECT 1 FROM CLIENTE_CONTA WHERE ID_CLI = @cpf_cliente AND ID_CONTA = @id_conta)
        BEGIN
            THROW 50008, 'Cliente não é titular desta conta', 1;
        END
        
        -- Obter tipo da conta
        SELECT @tipo_conta = TIPO FROM CONTA WHERE ID = @id_conta;
        
        -- Atualizar senha se fornecida
        IF @nova_senha IS NOT NULL AND @nova_senha != ''
        BEGIN
            -- Validar nova senha, não é necessário atualizar, mas se atualizar deve seguir a regra de senha
            IF LEN(@nova_senha) < 8
            BEGIN
                THROW 50009, 'A senha deve ter pelo menos 8 caracteres', 1;
            END
            
            -- Contar dígitos numéricos na senha (método mais simples)
            SET @num_digitos = 0;
            SET @i = 1;
        
            WHILE @i <= LEN(@nova_senha)
            BEGIN
                SET @caractere = SUBSTRING(@nova_senha, @i, 1);
                IF @caractere LIKE '[0-9]'
                BEGIN
                    SET @num_digitos = @num_digitos + 1;
                END
                SET @i = @i + 1;
            END
        
            IF @num_digitos < 3
            BEGIN
                THROW 50002, 'A senha deve conter pelo menos 3 caracteres numéricos', 1;
            END
            
            UPDATE CLIENTE SET SENHA = @nova_senha WHERE CPF = @cpf_cliente;
        END
        
        -- Atualizar saldo
        IF @novo_saldo IS NOT NULL
        BEGIN
            UPDATE CONTA SET VALOR = @novo_saldo WHERE ID = @id_conta;
        END
        
        -- Atualizar limite de crédito (apenas para conta corrente)
        IF @novo_limite_credito IS NOT NULL AND @tipo_conta = 'CORRENTE'
        BEGIN
            UPDATE CORRENTE SET LIMITE_CREDITO = @novo_limite_credito 
            WHERE ID_CONTA = @id_conta;
        END
        
        -- Atualizar rendimento (apenas para poupança)
        IF @novo_rendimento IS NOT NULL AND @tipo_conta = 'POUPANCA'
        BEGIN
            UPDATE POUPANCA SET RENDIMENTO = @novo_rendimento 
            WHERE ID_CONTA = @id_conta;
        END
        
        COMMIT TRANSACTION;
        
        SELECT 'Dados atualizados com sucesso' AS MENSAGEM;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END

CREATE PROCEDURE EXCLUIR_CLIENTE
    @cpf_cliente VARCHAR(14),
    @senha_cliente VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    
    DECLARE @senha_valida VARCHAR(100);
    DECLARE @qtd_contas INT;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Validar login do cliente
        SELECT @senha_valida = SENHA 
        FROM CLIENTE 
        WHERE CPF = @cpf_cliente;
        
        IF @senha_valida IS NULL OR @senha_valida != @senha_cliente
        BEGIN
            THROW 50011, 'Login ou senha inválidos', 1;
        END
        
        -- Verificar se o cliente possui contas conjuntas
        SELECT @qtd_contas = COUNT(DISTINCT CC.ID_CONTA)
        FROM CLIENTE_CONTA CC
        INNER JOIN CONTA C ON CC.ID_CONTA = C.ID
        WHERE CC.ID_CLI = @cpf_cliente
        AND (
            SELECT COUNT(*) 
            FROM CLIENTE_CONTA CC2 
            WHERE CC2.ID_CONTA = CC.ID_CONTA
        ) > 1;
        
        IF @qtd_contas > 0
        BEGIN
            THROW 50012, 'Clientes com contas conjuntas não podem ser excluídos', 1;
        END
        
        -- Excluir relacionamentos
        DELETE FROM CLIENTE_CONTA WHERE ID_CLI = @cpf_cliente;
        
        -- Excluir cliente
        DELETE FROM CLIENTE WHERE CPF = @cpf_cliente;
        
        COMMIT TRANSACTION;
        
        SELECT 'Cliente excluído com sucesso' AS MENSAGEM;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END