export LITELLM_MASTER_KEY="sk-1234"      # 这是代理服务的主密钥
export UI_USERNAME="admin"       # 设置你想要的UI用户名
export UI_PASSWORD="admin"       # 设置你想要的UI密码

export DATABASE_URL="postgresql://parkeryu@localhost:5432/litellm"
npx prisma generate --schema ./litellm/proxy/schema.prisma

uv run litellm --config config.yaml --port 4000
