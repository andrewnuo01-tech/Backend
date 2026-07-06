CREATE DATABASE IF NOT EXISTS dnb_smart_home;
USE dnb_smart_home;

DROP TABLE IF EXISTS Security_Log;
DROP TABLE IF EXISTS Sensor_Data_Log;       -- 统一传感器时序日志表
DROP TABLE IF EXISTS Sub_Gas_Sensor;         -- 专属传感器：气体/烟雾
DROP TABLE IF EXISTS Sub_Light_Sensor;       -- 专属传感器：光照
DROP TABLE IF EXISTS Sub_Temp_Hum_Sensor;    -- 专属传感器：温湿度
DROP TABLE IF EXISTS Sensor_Registry;        -- 传感器子类总表
DROP TABLE IF EXISTS Device_Log;             -- 控制类设备状态变更日志表
DROP TABLE IF EXISTS Sub_Fan_Config;         -- 执行机构：风扇
DROP TABLE IF EXISTS Sub_Light_Config;       -- 执行机构：灯
DROP TABLE IF EXISTS Device_Superclass;      -- 设备超级基类
DROP TABLE IF EXISTS User_Table;             -- 核心用户白名单（撤销其他，仅保留人类）

-- =========================================================================
-- 1. 用户白名单表 (User_Table) —— 唯一的实体白名单
-- =========================================================================
CREATE TABLE User_Table (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    username VARCHAR(50) NOT NULL,
    role VARCHAR(20) DEFAULT 'Guest',             -- 'Admin', 'Family', 'Guest'
    face_feature_path VARCHAR(255) NULL,          -- 纯粹服务于“2真1假”人脸识别的底片路径
    license_plate VARCHAR(20) NULL,               -- 选填：车牌纯文本（仅作为用户属性，不单独建表）
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- =========================================================================
-- 2. 设备超级基类表 (Device_Superclass)
-- =========================================================================
CREATE TABLE Device_Superclass (
    device_id INT AUTO_INCREMENT PRIMARY KEY,
    device_name VARCHAR(50) NOT NULL,             -- 如: '客厅温湿度计', '前门锁'
    device_class VARCHAR(30) NOT NULL,            -- 类型标识: 'SENSOR', 'LIGHT', 'FAN', 'CAMERA'
    location VARCHAR(50) DEFAULT 'Living_Room',
    is_online BOOLEAN DEFAULT TRUE,
    global_status VARCHAR(20) DEFAULT 'OFF',
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

-- =========================================================================
-- 3. 执行机构子类扩展表群 (灯、风扇)
-- =========================================================================
CREATE TABLE Sub_Light_Config (
    device_id INT PRIMARY KEY,
    brightness INT DEFAULT 100,
    color_temp INT DEFAULT 4000,
    CONSTRAINT fk_light_super FOREIGN KEY (device_id) REFERENCES Device_Superclass(device_id) ON DELETE CASCADE
);

CREATE TABLE Sub_Fan_Config (
    device_id INT PRIMARY KEY,
    fan_speed INT DEFAULT 1,
    is_oscillating BOOLEAN DEFAULT FALSE,
    CONSTRAINT fk_fan_super FOREIGN KEY (device_id) REFERENCES Device_Superclass(device_id) ON DELETE CASCADE
);

-- =========================================================================
-- 4. 传感器二级
-- =========================================================================

-- (A) 传感器总配置表
CREATE TABLE Sensor_Registry (
    device_id INT PRIMARY KEY,
    sensor_type VARCHAR(30) NOT NULL,             -- 'TEMP_HUM', 'LIGHT', 'GAS'
    report_interval INT DEFAULT 5,                -- 上报频率（秒）
    CONSTRAINT fk_sensor_reg_super FOREIGN KEY (device_id) REFERENCES Device_Superclass(device_id) ON DELETE CASCADE
);

-- (B) 延伸子类一：温湿度传感器
CREATE TABLE Sub_Temp_Hum_Sensor (
    device_id INT PRIMARY KEY,
    temp_unit VARCHAR(10) DEFAULT 'Celsius',
    temp_offset DECIMAL(3,2) DEFAULT 0.00,
    CONSTRAINT fk_temphum_reg FOREIGN KEY (device_id) REFERENCES Sensor_Registry(device_id) ON DELETE CASCADE
);

-- (C) 延伸子类二：光照传感器
CREATE TABLE Sub_Light_Sensor (
    device_id INT PRIMARY KEY,
    gain_mode VARCHAR(20) DEFAULT 'High_Res',
    CONSTRAINT fk_light_reg FOREIGN KEY (device_id) REFERENCES Sensor_Registry(device_id) ON DELETE CASCADE
);

-- (D) 延伸子类三：气体/烟雾传感器
CREATE TABLE Sub_Gas_Sensor (
    device_id INT PRIMARY KEY,
    alarm_threshold DECIMAL(5,2) DEFAULT 20.00,
    CONSTRAINT fk_gas_reg FOREIGN KEY (device_id) REFERENCES Sensor_Registry(device_id) ON DELETE CASCADE
);

-- =========================================================================
-- 5. 【日志流与审计层】
-- =========================================================================

-- (A) 统一传感器时序数据日志表：对应不同类型的 sensor 读数归流
CREATE TABLE Sensor_Data_Log (
    log_id BIGINT AUTO_INCREMENT PRIMARY KEY,
    device_id INT NOT NULL,                        -- 关联到具体传感器
    sensor_class VARCHAR(30) NOT NULL,            -- 区分这次上报是 'TEMP', 'HUM', 'LIGHT', 'GAS'
    reading_value DECIMAL(6,2) NOT NULL,           -- 统一的数字读数
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_data_log_sensor FOREIGN KEY (device_id) REFERENCES Sensor_Registry(device_id) ON DELETE CASCADE
);

-- (B) 控制类设备变更日志表：只负责流水式记录灯、风扇的开关调档历史
CREATE TABLE Device_Log (
    log_id BIGINT AUTO_INCREMENT PRIMARY KEY,
    device_id INT NOT NULL,
    data_key VARCHAR(50) NOT NULL,                 -sensor_registrysensor_registry- 如: 'brightness', 'fan_speed'
    data_value VARCHAR(50) NOT NULL,               -- 如: '80', '3'
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_log_super FOREIGN KEY (device_id) REFERENCES Device_Superclass(device_id) ON DELETE CASCADE
);

-- (C) 安防与 AI 智能识别事件日志表 —— 
-- 作用：YOLO 只识别人类，进行“2真1假”鉴权审计
CREATE TABLE Security_Log (
    event_id BIGINT AUTO_INCREMENT PRIMARY KEY,
    device_id INT NOT NULL,                        -- 指向触发事件的摄像头 ID
    user_id INT NULL,                              -- 唯一的实体外键：识别成功关联用户，识别失败/假人脸则为 NULL
    event_type VARCHAR(50) NOT NULL,             -- 'Face_Verify_Success', 'Fake_Face_Alert', 'Stranger_Detected'
    event_details TEXT NOT NULL,                  -- 详细文字描述
    snapshot_path VARCHAR(255) NULL,              -- 抓拍现场图片路径
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    
    CONSTRAINT fk_sec_device FOREIGN KEY (device_id) REFERENCES Device_Superclass(device_id) ON DELETE CASCADE,
    CONSTRAINT fk_sec_user FOREIGN KEY (user_id) REFERENCES User_Table(user_id) ON DELETE SET NULL
);