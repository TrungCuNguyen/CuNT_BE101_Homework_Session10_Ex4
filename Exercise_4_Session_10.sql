-- Tạo bảng sản phẩm
CREATE TABLE products
(
    id    SERIAL PRIMARY KEY,
    name  VARCHAR(100) NOT NULL,
    stock INT          NOT NULL CHECK (stock >= 0) -- Không cho phép tồn kho âm
);

-- Tạo bảng đơn hàng
CREATE TABLE orders
(
    id         SERIAL PRIMARY KEY,
    product_id INT REFERENCES products (id),
    quantity   INT NOT NULL CHECK (quantity > 0)
);

-- Chèn dữ liệu mẫu 2 sản phẩm điện thoại
INSERT INTO products (name, stock)
VALUES ('iPhone 15', 50),
       ('Samsung S24', 30);


CREATE OR REPLACE FUNCTION fn_update_stock_on_order()
    RETURNS TRIGGER AS $$
DECLARE
    current_stock INT;
BEGIN
    -- 1. TRƯỜNG HỢP: THÊM ĐƠN HÀNG MỚI (INSERT)
    IF (TG_OP = 'INSERT') THEN
        -- Lấy số lượng tồn kho hiện tại của sản phẩm
        SELECT stock INTO current_stock FROM products WHERE id = NEW.product_id;

        -- Kiểm tra xem kho còn đủ hàng không
        IF (NEW.quantity > current_stock) THEN
            RAISE EXCEPTION 'Xin lỗi, sản phẩm này chỉ còn % sản phẩm trong kho (Bạn yêu cầu %)', current_stock, NEW.quantity;
        END IF;

        -- Đủ hàng thì tiến hành trừ kho
        UPDATE products
        SET stock = stock - NEW.quantity
        WHERE id = NEW.product_id;
        RETURN NEW;

        -- 2. TRƯỜNG HỢP: SỬA ĐƠN HÀNG (UPDATE)
    ELSIF (TG_OP = 'UPDATE') THEN
        -- Nếu khách đổi sang một sản phẩm khác hoàn toàn
        IF (OLD.product_id <> NEW.product_id) THEN
            SELECT stock INTO current_stock FROM products WHERE id = NEW.product_id;
            IF (NEW.quantity > current_stock) THEN
                RAISE EXCEPTION 'Sản phẩm mới đổi chỉ còn % trong kho, không đủ cung cấp %', current_stock, NEW.quantity;
            END IF;

            -- Trả kho sản phẩm cũ, trừ kho sản phẩm mới
            UPDATE products SET stock = stock + OLD.quantity WHERE id = OLD.product_id;
            UPDATE products SET stock = stock - NEW.quantity WHERE id = NEW.product_id;

            -- Nếu chỉ tăng/giảm số lượng của cùng sản phẩm cũ
        ELSE
            SELECT stock INTO current_stock FROM products WHERE id = NEW.product_id;
            -- Số lượng cần lấy thêm = Số lượng mới - Số lượng cũ
            -- Nếu số lượng cần lấy thêm lớn hơn số đang có sẵn trong kho thì báo lỗi
            IF ((NEW.quantity - OLD.quantity) > current_stock) THEN
                RAISE EXCEPTION 'Không thể tăng số lượng lên %. Kho chỉ còn % sản phẩm (Đã lấy % ở đơn cũ)',
                    NEW.quantity, current_stock, OLD.quantity;
            END IF;

            UPDATE products
            SET stock = stock - (NEW.quantity - OLD.quantity)
            WHERE id = NEW.product_id;
        END IF;
        RETURN NEW;

        -- 3. TRƯỜNG HỢP: XÓA ĐƠN HÀNG (DELETE) -> (Xóa thì luôn luôn được vì chỉ trả lại hàng)
    ELSIF (TG_OP = 'DELETE') THEN
        UPDATE products
        SET stock = stock + OLD.quantity
        WHERE id = OLD.product_id;
        RETURN OLD;
    END IF;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_orders_stock_sync
    AFTER INSERT OR UPDATE OR DELETE ON orders
    FOR EACH ROW
EXECUTE FUNCTION fn_update_stock_on_order();

INSERT INTO orders (product_id, quantity) VALUES (1, 5);
UPDATE orders SET quantity = 40 WHERE id = 1;
UPDATE orders SET quantity = 60 WHERE id = 1;

SELECT * FROM products WHERE id = 1;