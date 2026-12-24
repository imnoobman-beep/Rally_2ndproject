package com.rally.member;

import com.rally.member.controller.MemberController;
import com.rally.member.dto.MemberDto;
import com.rally.member.service.MemberService;
import java.lang.reflect.Field;
import java.lang.reflect.Proxy;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpSession;

/** Checks GET /api/members/me, which the app uses to stay logged in after a restart. */
public class MemberSessionCheck {
    private static HttpServletRequest request(Object loginId, boolean hasSession) {
        ClassLoader loader = MemberSessionCheck.class.getClassLoader();
        HttpSession session = (HttpSession) Proxy.newProxyInstance(loader, new Class<?>[] {HttpSession.class},
                (p, m, a) -> m.getName().equals("getAttribute") && "loginId".equals(a[0]) ? loginId : null);
        return (HttpServletRequest) Proxy.newProxyInstance(loader, new Class<?>[] {HttpServletRequest.class},
                (p, m, a) -> m.getName().equals("getSession") && hasSession ? session : null);
    }

    private static void check(boolean ok, String name) {
        if (!ok) throw new AssertionError(name);
    }

    public static void main(String[] args) throws Exception {
        MemberController controller = new MemberController();
        Field field = MemberController.class.getDeclaredField("memberService");
        field.setAccessible(true);
        field.set(controller, new MemberService() {
            @Override public MemberDto findById(String id) {
                if (!"test".equals(id)) return null;
                MemberDto user = new MemberDto();
                user.setId(id);
                return user;
            }
        });
        check(controller.me(request(null, false)).getStatusCodeValue() == 401, "no session");
        check(controller.me(request(null, true)).getStatusCodeValue() == 401, "anonymous session");
        check(controller.me(request("deleted", true)).getStatusCodeValue() == 401, "deleted member");
        var ok = controller.me(request("test", true));
        check(ok.getStatusCodeValue() == 200
                && "test".equals(((MemberDto) ok.getBody().get("user")).getId()), "logged in member");
        System.out.println("PASS: 4 login restore checks");
    }
}
