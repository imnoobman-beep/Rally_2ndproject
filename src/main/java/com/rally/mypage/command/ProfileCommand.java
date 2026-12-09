package com.rally.mypage.command;

import com.rally.mypage.dao.ProfileDao;
import com.rally.mypage.dto.ProfileDto;
import org.springframework.stereotype.Service;
import java.util.List;

@Service
public class ProfileCommand {
    private final ProfileDao dao;

    public ProfileCommand(ProfileDao dao) {
        this.dao = dao;
    }

    public List<ProfileDto> list() {
        return dao.findAll();
    }
}
