-- Northwind Database - 12 MySQL Queries
-- Compatible with MySQL 8.0+ (CTEs and window functions are used).
-- Assumed MySQL table names: customers, orders, employees, products,
-- categories, order_details.
-- Assumed order_details columns: OrderID, ProductID, UnitPrice, Quantity, Discount.
-- Order value / sales amount = UnitPrice * Quantity * (1 - Discount).

-- 1. Rank each customer by the total value of their orders (1 = highest).
WITH customer_sales AS (
    SELECT
        c.CustomerID,
        c.CompanyName,
        SUM(od.UnitPrice * od.Quantity * (1 - od.Discount)) AS total_order_value
    FROM customers AS c
    JOIN orders AS o ON o.CustomerID = c.CustomerID
    JOIN order_details AS od ON od.OrderID = o.OrderID
    GROUP BY c.CustomerID, c.CompanyName
)
SELECT
    CustomerID,
    CompanyName,
    total_order_value,
    RANK() OVER (ORDER BY total_order_value DESC) AS customer_rank
FROM customer_sales
ORDER BY customer_rank, CustomerID;


-- 2. Find the second-highest DISTINCT product unit price in each category.
WITH ranked_prices AS (
    SELECT
        c.CategoryID,
        c.CategoryName,
        p.ProductID,
        p.ProductName,
        p.UnitPrice,
        DENSE_RANK() OVER (
            PARTITION BY c.CategoryID
            ORDER BY p.UnitPrice DESC
        ) AS price_rank
    FROM categories AS c
    JOIN products AS p ON p.CategoryID = c.CategoryID
)
SELECT CategoryID, CategoryName, ProductID, ProductName, UnitPrice
FROM ranked_prices
WHERE price_rank = 2
ORDER BY CategoryName, ProductName;


-- 3. Calculate each employee's total sales and a running cumulative total.
WITH employee_sales AS (
    SELECT
        e.EmployeeID,
        CONCAT(e.FirstName, ' ', e.LastName) AS employee_name,
        COALESCE(SUM(od.UnitPrice * od.Quantity * (1 - od.Discount)), 0) AS total_sales
    FROM employees AS e
    LEFT JOIN orders AS o ON o.EmployeeID = e.EmployeeID
    LEFT JOIN order_details AS od ON od.OrderID = o.OrderID
    GROUP BY e.EmployeeID, e.FirstName, e.LastName
)
SELECT
    EmployeeID,
    employee_name,
    total_sales,
    SUM(total_sales) OVER (
        ORDER BY total_sales DESC, EmployeeID
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total
FROM employee_sales
ORDER BY total_sales DESC, EmployeeID;


-- 4. Employees whose average order value is above the average order value
--    of all orders handled by all employees.
WITH order_values AS (
    SELECT
        o.EmployeeID,
        o.OrderID,
        SUM(od.UnitPrice * od.Quantity * (1 - od.Discount)) AS order_value
    FROM orders AS o
    JOIN order_details AS od ON od.OrderID = o.OrderID
    GROUP BY o.EmployeeID, o.OrderID
), employee_averages AS (
    SELECT EmployeeID, AVG(order_value) AS average_order_value
    FROM order_values
    GROUP BY EmployeeID
)
SELECT
    e.EmployeeID,
    CONCAT(e.FirstName, ' ', e.LastName) AS employee_name,
    ea.average_order_value
FROM employee_averages AS ea
JOIN employees AS e ON e.EmployeeID = ea.EmployeeID
WHERE ea.average_order_value > (SELECT AVG(order_value) FROM order_values)
ORDER BY ea.average_order_value DESC;


-- 5. Employee(s) who processed the most orders in each year (ties included).
WITH yearly_employee_orders AS (
    SELECT
        YEAR(o.OrderDate) AS order_year,
        o.EmployeeID,
        COUNT(*) AS number_of_orders
    FROM orders AS o
    WHERE o.OrderDate IS NOT NULL
    GROUP BY YEAR(o.OrderDate), o.EmployeeID
), ranked_yearly_orders AS (
    SELECT
        order_year,
        EmployeeID,
        number_of_orders,
        RANK() OVER (
            PARTITION BY order_year
            ORDER BY number_of_orders DESC
        ) AS yearly_rank
    FROM yearly_employee_orders
)
SELECT
    r.order_year,
    e.EmployeeID,
    CONCAT(e.FirstName, ' ', e.LastName) AS employee_name,
    r.number_of_orders
FROM ranked_yearly_orders AS r
JOIN employees AS e ON e.EmployeeID = r.EmployeeID
WHERE r.yearly_rank = 1
ORDER BY r.order_year, employee_name;


-- 6. Top 3 most expensive products in each category (ties included).
WITH ranked_products AS (
    SELECT
        c.CategoryID,
        c.CategoryName,
        p.ProductID,
        p.ProductName,
        p.UnitPrice,
        RANK() OVER (
            PARTITION BY c.CategoryID
            ORDER BY p.UnitPrice DESC
        ) AS price_rank
    FROM categories AS c
    JOIN products AS p ON p.CategoryID = c.CategoryID
)
SELECT CategoryID, CategoryName, ProductID, ProductName, UnitPrice, price_rank
FROM ranked_products
WHERE price_rank <= 3
ORDER BY CategoryName, price_rank, ProductName;


-- 7. Rank products by total sales amount within each category
--    (rank 1 = highest-selling product).
WITH product_sales AS (
    SELECT
        c.CategoryID,
        c.CategoryName,
        p.ProductID,
        p.ProductName,
        COALESCE(SUM(od.UnitPrice * od.Quantity * (1 - od.Discount)), 0) AS total_sales
    FROM categories AS c
    JOIN products AS p ON p.CategoryID = c.CategoryID
    LEFT JOIN order_details AS od ON od.ProductID = p.ProductID
    GROUP BY c.CategoryID, c.CategoryName, p.ProductID, p.ProductName
)
SELECT
    CategoryID,
    CategoryName,
    ProductID,
    ProductName,
    total_sales,
    RANK() OVER (
        PARTITION BY CategoryID
        ORDER BY total_sales DESC
    ) AS sales_rank
FROM product_sales
ORDER BY CategoryName, sales_rank, ProductName;


-- 8. Find the highest-value order handled by each employee (ties included).
WITH order_values AS (
    SELECT
        o.EmployeeID,
        o.OrderID,
        o.OrderDate,
        o.CustomerID,
        SUM(od.UnitPrice * od.Quantity * (1 - od.Discount)) AS order_value
    FROM orders AS o
    JOIN order_details AS od ON od.OrderID = o.OrderID
    GROUP BY o.EmployeeID, o.OrderID, o.OrderDate, o.CustomerID
), ranked_orders AS (
    SELECT
        order_values.*,
        RANK() OVER (
            PARTITION BY EmployeeID
            ORDER BY order_value DESC
        ) AS order_rank
    FROM order_values
)
SELECT
    e.EmployeeID,
    CONCAT(e.FirstName, ' ', e.LastName) AS employee_name,
    r.OrderID,
    r.OrderDate,
    r.CustomerID,
    r.order_value
FROM ranked_orders AS r
JOIN employees AS e ON e.EmployeeID = r.EmployeeID
WHERE r.order_rank = 1
ORDER BY e.EmployeeID, r.OrderID;


-- 9. Total sales per category and each category's percentage of all sales.
WITH category_sales AS (
    SELECT
        c.CategoryID,
        c.CategoryName,
        SUM(od.UnitPrice * od.Quantity * (1 - od.Discount)) AS total_sales
    FROM categories AS c
    JOIN products AS p ON p.CategoryID = c.CategoryID
    JOIN order_details AS od ON od.ProductID = p.ProductID
    GROUP BY c.CategoryID, c.CategoryName
)
SELECT
    CategoryID,
    CategoryName,
    total_sales,
    ROUND(100.0 * total_sales / NULLIF(SUM(total_sales) OVER (), 0), 2) AS sales_percentage
FROM category_sales
ORDER BY total_sales DESC;


-- 10. Customers whose total order value is above the average customer total.
--     The average is calculated across customers who have at least one order.
WITH customer_totals AS (
    SELECT
        c.CustomerID,
        c.CompanyName,
        SUM(od.UnitPrice * od.Quantity * (1 - od.Discount)) AS total_order_value
    FROM customers AS c
    JOIN orders AS o ON o.CustomerID = c.CustomerID
    JOIN order_details AS od ON od.OrderID = o.OrderID
    GROUP BY c.CustomerID, c.CompanyName
)
SELECT CustomerID, CompanyName, total_order_value
FROM customer_totals
WHERE total_order_value > (SELECT AVG(total_order_value) FROM customer_totals)
ORDER BY total_order_value DESC;


-- 11. Find products that have never been ordered.
SELECT
    p.ProductID,
    p.ProductName,
    p.CategoryID,
    p.UnitPrice
FROM products AS p
WHERE NOT EXISTS (
    SELECT 1
    FROM order_details AS od
    WHERE od.ProductID = p.ProductID
)
ORDER BY p.ProductID;


-- 12. Calculate total sales per employee per year.
SELECT
    e.EmployeeID,
    CONCAT(e.FirstName, ' ', e.LastName) AS employee_name,
    YEAR(o.OrderDate) AS sales_year,
    SUM(od.UnitPrice * od.Quantity * (1 - od.Discount)) AS total_sales
FROM employees AS e
JOIN orders AS o ON o.EmployeeID = e.EmployeeID
JOIN order_details AS od ON od.OrderID = o.OrderID
WHERE o.OrderDate IS NOT NULL
GROUP BY e.EmployeeID, e.FirstName, e.LastName, YEAR(o.OrderDate)
ORDER BY e.EmployeeID, sales_year;
