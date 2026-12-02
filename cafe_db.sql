-- =====================================================================
-- 카페 러쉬 멀티플레이어 DB (전체 재생성 스크립트 - JOIN / 서브쿼리 / GROUP BY 버전)
-- Supabase SQL Editor에서 실행하세요.
-- 주의: 기존 테이블을 삭제하고 다시 만들기 때문에 기존 게임 데이터는 초기화됩니다.
--
-- [구성]
--  1) 테이블 / 기본 데이터(재료, 메뉴, 레시피)
--  2) 조회용 뷰 5개 (JOIN + GROUP BY + 서브쿼리)  ← game.html이 그대로 조회
--     v_inventory(재고+재료), v_recipe_book(레시피+메뉴+재료),
--     v_player_summary, v_menu_stats, v_daily_sales
--  3) 실습용 공개 정책(RLS)
-- 보유금은 별도 컬럼 없이 (총 수입 - 총 지출)로 계산합니다.
-- =====================================================================

DROP VIEW IF EXISTS v_inventory CASCADE;
DROP VIEW IF EXISTS v_recipe_book CASCADE;
DROP VIEW IF EXISTS v_daily_sales CASCADE;
DROP VIEW IF EXISTS v_menu_stats CASCADE;
DROP VIEW IF EXISTS v_player_summary CASCADE;
DROP TABLE IF EXISTS purchase_log CASCADE;
DROP TABLE IF EXISTS sales_log CASCADE;
DROP TABLE IF EXISTS player_inventory CASCADE;
DROP TABLE IF EXISTS recipes CASCADE;
DROP TABLE IF EXISTS menus CASCADE;
DROP TABLE IF EXISTS ingredients CASCADE;
DROP TABLE IF EXISTS players CASCADE;
DROP TABLE IF EXISTS ranking CASCADE;

-- ---------------------------------------------------------------------
-- 테이블
-- ---------------------------------------------------------------------
CREATE TABLE players (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    username VARCHAR(50) UNIQUE NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    -- 접속 시각. 30분 경과 판정에 사용합니다 (서버 시간 기준).
    connected_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    -- 눈으로 보기 위한 접속 시:분 (한국 시간, 예: 17:11)
    connected_time VARCHAR(5) NOT NULL DEFAULT to_char(NOW() AT TIME ZONE 'Asia/Seoul', 'HH24:MI')
);

CREATE UNIQUE INDEX players_username_ci_unique ON players (lower(username));

-- 공통 재료 정보. 재고는 player_inventory에 플레이어별로 저장합니다.
CREATE TABLE ingredients (
    id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL,
    icon VARCHAR(10),
    price INT NOT NULL CHECK (price >= 0),
    description TEXT
);

CREATE TABLE player_inventory (
    player_id UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    ingredient_id INT NOT NULL REFERENCES ingredients(id) ON DELETE CASCADE,
    stock INT NOT NULL DEFAULT 2 CHECK (stock >= 0),
    PRIMARY KEY (player_id, ingredient_id)
);

CREATE TABLE menus (
    id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL,
    price INT NOT NULL,
    icon VARCHAR(10),
    image_url TEXT
);

CREATE TABLE recipes (
    menu_id INT REFERENCES menus(id) ON DELETE CASCADE,
    ingredient_id INT REFERENCES ingredients(id) ON DELETE CASCADE,
    step_order INT NOT NULL,
    PRIMARY KEY (menu_id, step_order)
);

CREATE TABLE sales_log (
    id BIGSERIAL PRIMARY KEY,
    player_id UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    menu_id INT REFERENCES menus(id),
    success BOOLEAN,
    earned INT NOT NULL DEFAULT 0,
    result VARCHAR(20),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE purchase_log (
    id BIGSERIAL PRIMARY KEY,
    player_id UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    ingredient_id INT REFERENCES ingredients(id),
    quantity INT NOT NULL,
    total_cost INT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 랭킹: 외래키 없이 닉네임/순수익 값만 저장하고, 순수익 상위 10개만 유지합니다.
CREATE TABLE ranking (
    id BIGSERIAL PRIMARY KEY,
    nickname VARCHAR(50) NOT NULL,
    net_profit INT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ---------------------------------------------------------------------
-- 인덱스: 플레이어별로 판매/구매 기록을 찾는 조회(보유금 계산)를 빠르게
-- (기본키/UNIQUE 는 자동으로 인덱스가 생기지만, 외래키 컬럼은 자동으로 안 생김)
-- ---------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_sales_log_player    ON sales_log (player_id);
CREATE INDEX IF NOT EXISTS idx_purchase_log_player ON purchase_log (player_id);
CREATE INDEX IF NOT EXISTS idx_players_connected   ON players (connected_at);
CREATE INDEX IF NOT EXISTS idx_ranking_profit      ON ranking (net_profit DESC, created_at, id);

-- ---------------------------------------------------------------------
-- 기본 데이터
-- ---------------------------------------------------------------------
INSERT INTO ingredients (name, icon, price, description) VALUES
('에스프레소', '☕', 350, '진한 커피의 기본! 대부분의 커피 메뉴에 들어가요.'),
('물', '💧', 150, '아메리카노와 에이드에 쓰이는 기본 재료예요.'),
('얼음', '🧊', 250, '시원한 음료를 만들 때 사용돼요.'),
('우유', '🥛', 300, '라떼와 스무디의 부드러움을 책임져요.'),
('시럽', '🍯', 350, '달콤함을 더해 주는 재료예요.'),
('밀가루', '🌾', 450, '머핀과 케이크 같은 디저트의 기본이에요.'),
('계란', '🥚', 300, '디저트 반죽에 꼭 필요해요.'),
('휘핑크림', '🍦', 300, '스무디와 케이크 위에 올리는 크림이에요.'),
('딸기', '🍓', 450, '상큼달콤한 제철 과일이에요.'),
('블루베리', '🫐', 300, '머핀과 스무디에 들어가는 베리예요.'),
('오렌지', '🍊', 400, '에이드의 상큼함을 담당해요.'),
('초코', '🍫', 350, '초코라떼의 달콤쌉싸름한 맛이에요.');

INSERT INTO menus (name, price, icon) VALUES
('아메리카노', 1150, '☕'),
('아이스 아메리카노', 1650, '🧊'),
('카페라떼', 1500, '🥛'),
('초코라떼', 1800, '🍫'),
('딸기라떼', 1850, '🍓'),
('오렌지에이드', 2300, '🍹'),
('블루베리 스무디', 2300, '🫐'),
('블루베리 머핀', 1850, '🧁'),
('딸기 케이크', 2600, '🍰'),
('오렌지 타르트', 2150, '🥧'),
('초코프라페', 2400, '🧋');

INSERT INTO recipes (menu_id, ingredient_id, step_order) VALUES
(1,2,1),(1,1,2),
(2,3,1),(2,2,2),(2,1,3),
(3,1,1),(3,4,2),
(4,1,1),(4,12,2),(4,4,3),
(5,9,1),(5,3,2),(5,4,3),
(6,3,1),(6,11,2),(6,5,3),(6,2,4),
(7,3,1),(7,10,2),(7,4,3),(7,8,4),
(8,6,1),(8,7,2),(8,10,3),
(9,6,1),(9,7,2),(9,8,3),(9,9,4),
(10,6,1),(10,7,2),(10,11,3),
(11,12,1),(11,3,2),(11,4,3),(11,8,4);

-- ---------------------------------------------------------------------
-- 뷰 (game.html이 REST로 조회)
-- ---------------------------------------------------------------------

-- 인벤토리: 내 재고(player_inventory)에 재료 정보(ingredients)를 JOIN
CREATE VIEW v_inventory AS
SELECT pi.player_id,
       pi.ingredient_id,
       pi.stock,
       i.name,
       i.icon,
       i.price,
       i.description
FROM player_inventory pi
JOIN ingredients i ON i.id = pi.ingredient_id;

-- 레시피북: 레시피(recipes)에 메뉴(menus)와 재료(ingredients)를 JOIN
CREATE VIEW v_recipe_book AS
SELECT r.menu_id,
       m.name  AS menu_name,
       m.icon  AS menu_icon,
       m.price AS menu_price,
       r.step_order,
       r.ingredient_id,
       i.name  AS ingredient_name,
       i.icon  AS ingredient_icon
FROM recipes r
JOIN menus m       ON m.id = r.menu_id
JOIN ingredients i ON i.id = r.ingredient_id;

-- 플레이어 요약: players ← (판매 집계) ← (구매 집계) 를 LEFT JOIN.
-- 보유금(money) = 총 수입 - 총 지출
CREATE VIEW v_player_summary AS
SELECT p.id,
       p.username,
       COALESCE(s.total_income, 0) - COALESCE(b.total_spent, 0) AS money,
       p.connected_at,
       p.connected_time,
       COALESCE(s.total_income, 0) AS total_income,
       COALESCE(b.total_spent, 0)  AS total_spent,
       COALESCE(s.served_count, 0) AS served_count,
       COALESCE(s.fail_count, 0)   AS fail_count
FROM players p
LEFT JOIN (SELECT player_id,
                  SUM(earned) AS total_income,
                  SUM(CASE WHEN success = TRUE  THEN 1 ELSE 0 END) AS served_count,
                  SUM(CASE WHEN success = FALSE THEN 1 ELSE 0 END) AS fail_count
             FROM sales_log
            GROUP BY player_id) s ON s.player_id = p.id
LEFT JOIN (SELECT player_id,
                  SUM(total_cost) AS total_spent
             FROM purchase_log
            GROUP BY player_id) b ON b.player_id = p.id;

-- 메뉴별 통계: 플레이어 × 메뉴 전체 조합에 판매 기록을 LEFT JOIN 해서 GROUP BY
CREATE VIEW v_menu_stats AS
SELECT p.id AS player_id,
       m.id AS menu_id,
       m.name,
       COALESCE(SUM(CASE WHEN s.success = TRUE THEN 1 ELSE 0 END), 0)       AS sold,
       COALESCE(SUM(CASE WHEN s.result = 'angry_left' THEN 1 ELSE 0 END), 0) AS angry_left,
       COALESCE(SUM(s.earned), 0) AS revenue
FROM players p
CROSS JOIN menus m
LEFT JOIN sales_log s ON s.player_id = p.id AND s.menu_id = m.id
GROUP BY p.id, m.id, m.name;

-- 일별 매출: 플레이어·날짜별 GROUP BY (game.html이 최근 7일을 limit=7로 읽으므로 최신순 정렬 유지)
CREATE VIEW v_daily_sales AS
SELECT player_id,
       DATE(created_at) AS day,
       SUM(CASE WHEN success = TRUE  THEN 1 ELSE 0 END) AS sold,
       SUM(CASE WHEN success = FALSE THEN 1 ELSE 0 END) AS failed,
       SUM(earned) AS revenue
FROM sales_log
GROUP BY player_id, DATE(created_at)
ORDER BY day DESC;

-- ---------------------------------------------------------------------
-- 보안 (RLS)
-- ---------------------------------------------------------------------
-- 실습용 공개 정책. 실제 공개 서비스라면 Supabase Auth 기반 RLS로 교체해야 합니다.
ALTER TABLE players ENABLE ROW LEVEL SECURITY;
ALTER TABLE ingredients ENABLE ROW LEVEL SECURITY;
ALTER TABLE player_inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE menus ENABLE ROW LEVEL SECURITY;
ALTER TABLE recipes ENABLE ROW LEVEL SECURITY;
ALTER TABLE sales_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE purchase_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE ranking ENABLE ROW LEVEL SECURITY;

CREATE POLICY players_demo_all ON players FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY ingredients_demo_read ON ingredients FOR SELECT USING (true);
CREATE POLICY inventory_demo_all ON player_inventory FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY menus_demo_read ON menus FOR SELECT USING (true);
CREATE POLICY recipes_demo_read ON recipes FOR SELECT USING (true);
CREATE POLICY sales_demo_all ON sales_log FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY purchases_demo_all ON purchase_log FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY ranking_demo_all ON ranking FOR ALL USING (true) WITH CHECK (true);
