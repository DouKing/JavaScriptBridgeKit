;(function () {
  const nativeBridgeNamespaces = new Map();
  window.NativeBridge = new Proxy(Object.create(null), {
    get(_, namespace) {
      if (typeof namespace !== 'string') {
        return undefined;
      }
      if (nativeBridgeNamespaces.has(namespace)) {
        return nativeBridgeNamespaces.get(namespace);
      }

      const methods = new Map();
      const plugin = new Proxy({
        __proto__: null,
        async callMethod(method, parameters = null) {
          const handler = window.webkit?.messageHandlers?.[namespace];
          if (!handler) {
            throw new Error(`Not registered: ${namespace}`);
          }
          return await handler.postMessage({ method, parameters });
        },
        registerMethod(method, callback) {
          if (typeof method !== 'string') {
            throw new Error(`Method name must be a string`);
          }
          if (typeof callback !== 'function') {
            throw new Error(`Expected a function`);
          }
          methods.set(method, callback);
        },
        async invokeMethod(method, data) {
          const callback = methods.get(method);
          if (!callback) {
            throw new Error(`Unknown method: ${namespace}.${method}`);
          }
          return await callback(data);
        }
      }, {
        get(target, method) {
          if (typeof method !== 'string' || method === 'then') {
            return undefined;
          }
          if (method in target) {
            return target[method];
          }
          return async (data) => {
            return await target.callMethod(method, data);
          };
        }
      });

      nativeBridgeNamespaces.set(namespace, plugin);
      return plugin;
    }
  });
})();
