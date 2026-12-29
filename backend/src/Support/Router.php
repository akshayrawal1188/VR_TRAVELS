<?php
declare(strict_types=1);

namespace VRTravels\Support;

final class Router
{
    /** @var list<array{method: string, regex: string, handler: callable, middlewares: list<callable>}> */
    private array $routes = [];

    /** @param list<callable> $middlewares */
    public function add(string $method, string $pattern, callable $handler, array $middlewares = []): void
    {
        $regex = preg_replace('#\{([a-zA-Z_][a-zA-Z0-9_]*)\}#', '(?P<$1>[^/]+)', $pattern);
        $this->routes[] = [
            'method'      => strtoupper($method),
            'regex'       => '#^' . $regex . '$#',
            'handler'     => $handler,
            'middlewares' => $middlewares,
        ];
    }

    /** @param list<callable> $mw */
    public function get(string $pattern, callable $handler, array $mw = []): void { $this->add('GET', $pattern, $handler, $mw); }
    /** @param list<callable> $mw */
    public function post(string $pattern, callable $handler, array $mw = []): void { $this->add('POST', $pattern, $handler, $mw); }
    /** @param list<callable> $mw */
    public function put(string $pattern, callable $handler, array $mw = []): void { $this->add('PUT', $pattern, $handler, $mw); }
    /** @param list<callable> $mw */
    public function patch(string $pattern, callable $handler, array $mw = []): void { $this->add('PATCH', $pattern, $handler, $mw); }
    /** @param list<callable> $mw */
    public function delete(string $pattern, callable $handler, array $mw = []): void { $this->add('DELETE', $pattern, $handler, $mw); }

    public function dispatch(Request $request): void
    {
        $allowedMethods = [];
        foreach ($this->routes as $route) {
            if (!preg_match($route['regex'], $request->path, $matches)) {
                continue;
            }
            if ($route['method'] !== $request->method) {
                $allowedMethods[] = $route['method'];
                continue;
            }

            $params = [];
            foreach ($matches as $k => $v) {
                if (is_string($k)) {
                    $params[$k] = urldecode($v);
                }
            }
            $request->params = $params;

            foreach ($route['middlewares'] as $middleware) {
                $middleware($request);
            }

            ($route['handler'])($request);
            return;
        }

        if ($allowedMethods !== []) {
            throw new HttpException(405, 'Method not allowed.', 'METHOD_NOT_ALLOWED', ['allowed' => array_values(array_unique($allowedMethods))]);
        }

        throw new HttpException(404, "Endpoint not found: {$request->method} {$request->path}", 'NOT_FOUND');
    }
}
