from . import auth, business, config, database, logs, overview, services

ROUTERS = [auth.router, overview.router, business.router, services.router, database.router, config.router,
           logs.router]
