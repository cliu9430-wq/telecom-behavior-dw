-- ============================================================
-- 电信用户行为分析数仓项目
-- MySQL服务层数据库初始化
-- ============================================================

-- 1. 创建业务服务层数据库
CREATE DATABASE IF NOT EXISTS behavior_serving
    DEFAULT CHARACTER SET utf8mb4
    DEFAULT COLLATE utf8mb4_0900_bin;

-- 2. 查看数据库创建结果
SHOW CREATE DATABASE behavior_serving;

-- 3. 切换至业务服务层数据库
USE behavior_serving;

-- 4. 核验当前数据库
SELECT DATABASE();