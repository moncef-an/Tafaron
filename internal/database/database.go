package database

import (
	"database/sql"
	"fmt"

	_ "github.com/go-sql-driver/mysql" 
	"github.com/pressly/goose/v3"      
)

var db *sql.DB

func Connect(dsn string) error {
	connection, err := sql.Open("mysql", dsn)
	if err != nil {
		return fmt.Errorf("failed to open database: %w", err)
	}


	if err := connection.Ping(); err != nil {
		connection.Close()
		return fmt.Errorf("failed to ping database: %w", err)
	}

	if err := goose.SetDialect("mysql"); err != nil {
		connection.Close()
		return fmt.Errorf("failed to set goose dialect: %w", err)
	}

	
	if err := goose.Up(connection, "./migration"); err != nil {
		connection.Close()
		return fmt.Errorf("failed to run migrations: %w", err)
	}

	db = connection
	return nil
}

func GetDB() *sql.DB {
	return db
}