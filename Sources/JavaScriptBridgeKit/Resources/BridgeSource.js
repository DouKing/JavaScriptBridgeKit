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
      function validateMethod(method, callback) {
        if (!method || typeof method !== 'string' || typeof callback !== 'function') {
          throw new TypeError(`Method name must be a string and callback must be a function`);
        }
        if (methods.has(method)) {
          throw new Error(`Already registered: ${namespace}.${method}`);
        }
      }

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
          validateMethod(method, callback);
          methods.set(method, callback);
        },
        registerPlugin(callbacks) {
          if (!callbacks || typeof callbacks !== 'object' || Array.isArray(callbacks)) {
            throw new TypeError(`Expected an object with method names as keys and functions as values`);
          }
          for (const [method, callback] of Object.entries(callbacks)) {
            this.registerMethod(method, callback);
          }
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
