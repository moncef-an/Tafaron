package redis

import (
	"context"

	"github.com/redis/go-redis/v9"
)

var rdb *redis.Client
var ctx = context.Background()

func Connect (RedisAddr,password string)error{
	rdb = redis.NewClient(&redis.Options{
		Addr: RedisAddr,
		Password: password,
		DB: 0,
	})
	if err := rdb.Ping(ctx).Err() ; err != nil{
		return err 
	}
	return nil
}

func GetRdb ()*redis.Client{
	return rdb
}